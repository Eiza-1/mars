#!/usr/bin/env perl
# MARS ETA engine. Hooks call this directly: one perl process per hook keeps each call
# near 100 ms even on Windows, where every extra program start is expensive.
# Core perl only (JSON::PP), so it runs wherever Git for Windows does.
#
# Hook subcommands read the payload on stdin, print nothing, and always exit 0:
#   perl eta.pl start --agent <a>     a shell command is about to run
#   perl eta.pl end --agent <a>       a tool call finished
#   perl eta.pl turn-start            the user sent a prompt (Claude Code)
#   perl eta.pl turn-end              the agent finished its turn (Claude Code)
# Helpers:
#   perl eta.pl extract <agent>       payload on stdin -> "id<TAB>command" for shell tools
#   perl eta.pl key <command>         command key used to group runs
#   perl eta.pl display <command>     one-line display text, at most 24 characters
#   perl eta.pl line [--idle]         the progress line while a command runs, else nothing;
#                                     --idle shows "idle" and the last turn instead (side window)
# Agents: claude codex gemini copilot cursor. Data: $MARS_ETA_DIR, default ~/.mars/eta.
use strict;
use warnings;
use JSON::PP;
use File::Spec;

my %HOOK = map { $_ => 1 } qw(start end turn-start turn-end);
my ($sub, @rest) = @ARGV;
$sub = '' unless defined $sub;
my $agent = 'claude';
for (my $i = 0; $i < @rest; $i++) {
    if ($rest[$i] eq '--agent') { $agent = $rest[$i + 1] // ''; $i++; }
    elsif ($rest[$i] =~ /^--agent=(.*)$/) { $agent = $1; }
}

if ($HOOK{$sub}) {
    # Nothing a hook does may reach the agent: no output, no failure.
    open STDOUT, '>', File::Spec->devnull;
    open STDERR, '>', File::Spec->devnull;
    local $SIG{__WARN__} = sub { };
    eval {
        my $raw = do { local $/; <STDIN> };
        if ($sub eq 'start') { hook_start($raw) }
        elsif ($sub eq 'end') { hook_end($raw) }
        elsif ($sub eq 'turn-start') { turn_start($raw) }
        else { turn_end($raw) }
    };
    exit 0;
}

binmode STDOUT, ':utf8';
if ($sub eq 'extract') {
    my $raw = do { local $/; <STDIN> };
    my ($id, $cmd) = extract($rest[0] // '', $raw);
    print "$id\t$cmd\n" if defined $cmd;
    exit 0;
}
if ($sub eq 'key' || $sub eq 'display') {
    my $text = decode_bytes($rest[0] // '');
    print(($sub eq 'key' ? key_of($text) : display_of($text)), "\n");
    exit 0;
}
if ($sub eq 'line') {
    my $out = line(scalar grep { $_ eq '--idle' } @rest);
    print "$out\n" if $out ne '';
    exit 0;
}
if ($sub eq 'merge') { my $code = eval { merge(@rest[0 .. 3]) }; print $@ unless defined $code; exit($code // 1); }
if ($sub eq 'unmerge') { my $code = eval { unmerge(@rest[0 .. 1]) }; print $@ unless defined $code; exit($code // 1); }
print STDERR "Usage: eta.pl start|end|turn-start|turn-end [--agent <a>] | extract <a> | key <cmd> | display <cmd> | line\n";
exit 2;

# ---------- data ----------

sub dir { return $ENV{MARS_ETA_DIR} || (($ENV{HOME} || $ENV{USERPROFILE} || '.') . '/.mars/eta'); }
sub stale { return 6 * 3600; }    # a command "running" this long was killed before its end hook fired
sub now { return defined $ENV{MARS_ETA_NOW} && $ENV{MARS_ETA_NOW} ne '' ? int($ENV{MARS_ETA_NOW}) : time; }

sub read_lines {
    my ($name) = @_;
    open my $fh, '<:utf8', dir() . "/$name" or return ();
    my @lines = map { s/\r?\n\z//r } <$fh>;
    close $fh;
    return grep { $_ ne '' } @lines;
}

# Replace a data file atomically so parallel hooks never leave it half-written.
sub write_lines {
    my ($name, @lines) = @_;
    my $tmp = dir() . "/.tmp.$$." . int(rand(1e9));
    open my $fh, '>:utf8', $tmp or die;
    print $fh map { "$_\n" } @lines;
    close $fh or die;
    rename $tmp, dir() . "/$name" or do { unlink $tmp; die };
}

sub ensure_dir {
    my $d = dir();
    return 1 if -d $d;
    require File::Path;
    File::Path::make_path($d);
    return -d $d;
}

# ---------- payloads ----------

sub decode_bytes {
    my ($s) = @_;
    my $copy = $s;
    return utf8::decode($copy) ? $copy : $s;
}

# Hook input arrives as UTF-8 bytes; a nested JSON string (Copilot toolArgs) is already characters.
sub decode_json_text {
    my ($text, $chars) = @_;
    return undef unless defined $text && $text ne '';
    my $json = JSON::PP->new->allow_nonref;
    $json->utf8 unless $chars;
    my $data = eval { $json->decode($text) };
    return ref $data eq 'HASH' ? $data : undef;
}

sub str { my ($v) = @_; return defined $v && !ref $v ? "$v" : ''; }

# Claude Code sends the same session_id to every hook and to the status line; other agents send none.
sub session_of { my ($in) = @_; return ref $in eq 'HASH' ? str($in->{session_id}) =~ s/[\t\r\n]//gr : ''; }

# Codex documents tool_input.command as a string; accept an argv array too.
sub command_of {
    my ($v) = @_;
    return join(' ', grep { defined && !ref } @$v) if ref $v eq 'ARRAY';
    return str($v);
}

sub input_command {
    my ($in) = @_;
    return command_of(ref $in->{tool_input} eq 'HASH' ? $in->{tool_input}{command} : undef);
}

# Returns (id, command) for a shell tool call, or () for anything else.
sub extract {
    my ($who, $raw) = @_;
    my $in = ref $raw ? $raw : decode_json_text($raw);
    return () unless $in;
    my ($id, $command) = ('', '');
    # A background command returns at once; timing it would record 0 s for a long job.
    return () if ref $in->{tool_input} eq 'HASH' && $in->{tool_input}{run_in_background};
    if ($who eq 'claude' || $who eq 'codex') {
        my $tool = str($in->{tool_name});
        return () unless $tool eq 'Bash' || ($who eq 'claude' && $tool eq 'PowerShell');
        $id = str($in->{tool_use_id});
        $command = input_command($in);
    } elsif ($who eq 'gemini') {
        return () unless str($in->{tool_name}) eq 'run_shell_command';
        $command = input_command($in);
    } elsif ($who eq 'copilot') {
        my $tool = str($in->{toolName}) || str($in->{tool_name});
        return () unless $tool =~ /^(bash|powershell|shell)$/i;
        # toolArgs is typed "unknown" in the docs: it may arrive as a JSON string or an object.
        my $args = exists $in->{toolArgs} ? $in->{toolArgs} : $in->{tool_input};
        $args = decode_json_text($args, 1) if defined $args && !ref $args;
        $command = command_of(ref $args eq 'HASH' ? $args->{command} : undef);
    } elsif ($who eq 'cursor') {
        $command = str($in->{command});
    } else {
        return ();
    }
    for ($id, $command) { s/[\t\r\n]+/ /g; s/^\s+|\s+$//g; }
    return () if $command eq '';
    return ($id, $command);
}

# Key that groups runs of "the same" command: first two words, three for "run"/"exec"
# launchers, after dropping VAR=value prefixes and a leading "cd <dir> &&".
sub key_of {
    my @words = split ' ', ($_[0] =~ s/[\t\r\n]/ /gr);
    my @out;
    for (my $i = 0; $i < @words; $i++) {
        my $w = $words[$i];
        next if !@out && $w =~ /^[A-Za-z_][A-Za-z0-9_]*=/;
        if (!@out && $w eq 'cd' && ($words[$i + 2] // '') eq '&&') { $i += 2; next; }
        push @out, $w;
        last if @out == 2 && $w ne 'run' && $w ne 'exec';
        last if @out == 3;
    }
    return join ' ', @out;
}

# The first command only, without heredoc bodies, pipes, redirections or setup, cut at a word.
sub display_of {
    my ($first) = grep { /\S/ } split /\r?\n/, $_[0];
    $first = ($first // '') =~ s/\t/ /gr =~ s/\s*\d*<<.*//r;
    my @parts = split /\s*(?:&&|\|\||[|;])\s*/, $first;
    shift @parts while @parts > 1 && $parts[0] =~ /^\s*cd(?:\s|$)/;
    my @words;
    my $skip = 0;
    for my $w (split ' ', $parts[0] // '') {
        if ($skip) { $skip = 0; next; }
        next if !@words && $w =~ /^[A-Za-z_][A-Za-z0-9_]*=/;
        if ($w =~ /^[0-9&]*[<>]/) { $skip = $w =~ /^[0-9&]*[<>]+&?$/; next; }
        push @words, $w;
    }
    my $out = '';
    for my $w (@words) {
        my $next = $out eq '' ? $w : "$out $w";
        last if length $next > 24;
        $out = $next;
    }
    return $out eq '' ? substr($words[0] // '', 0, 24) : $out;
}

# ---------- hooks ----------

# running: id, key, display, start, session. Entries past stale() are dropped on the next start.
sub hook_start {
    my ($raw) = @_;
    my $in = decode_json_text($raw) or return;
    my ($id, $cmd) = extract($agent, $in) or return;
    ensure_dir() or return;
    my $now = now();
    my @live = grep { my @f = split /\t/, $_, -1; @f >= 4 && $now - $f[3] <= stale() } read_lines('running');
    write_lines('running', @live, join("\t", $id, key_of($cmd), display_of($cmd), $now, session_of($in)));
}

# turn: one line per session: session, start, steps, end (empty while the turn runs).
sub turns { return map { [(split /\t/, $_, -1)[0 .. 3]] } read_lines('turn'); }
sub save_turns { write_lines('turn', map { join "\t", map { $_ // '' } @$_ } @_); }

sub add_step {
    my ($session) = @_;
    my @t = turns();
    my ($mine) = grep { $_->[0] eq $session } @t;
    return unless $mine && ($mine->[3] // '') eq '';
    $mine->[2] = ($mine->[2] || 0) + 1;
    save_turns(@t);
}

# When a turn starts or ends, nothing from that session is still in the foreground: this clears
# commands that failed, were denied, or were interrupted without an end hook.
sub drop_session_running {
    my ($session) = @_;
    my @running = read_lines('running');
    my @keep = grep { ((split /\t/, $_, -1)[4] // '') ne $session } @running;
    write_lines('running', @keep) if @keep != @running;
}

sub hook_end {
    my ($raw) = @_;
    my $in = decode_json_text($raw) or return;
    return unless -d dir();
    my $session = session_of($in);
    add_step($session);
    my ($id, $cmd) = extract($agent, $in) or return;
    my $display = display_of($cmd);
    my @running = read_lines('running');
    # Pair by tool id when the agent sends one, otherwise by the command text.
    my ($match) = reverse grep {
        my @f = split /\t/, $_, -1;
        $id ne '' ? $f[0] eq $id : ($f[0] eq '' && $f[2] eq $display && ($f[4] // '') eq $session);
    } @running;
    return unless defined $match;
    my (undef, $key, undef, $started) = split /\t/, $match, -1;
    my $dur = now() - $started;
    $dur = 0 if $dur < 0;
    my $removed = 0;
    write_lines('running', grep { $removed || $_ ne $match ? 1 : !($removed = 1) } @running);
    my @history = read_lines('history');
    my ($old) = map { (split /\t/, $_, 2)[1] } grep { (split /\t/)[0] eq $key } @history;
    my @durations = ((split ' ', $old // ''), $dur);
    @durations = @durations[-5 .. -1] if @durations > 5;
    write_lines('history', (grep { (split /\t/)[0] ne $key } @history), "$key\t@durations");
}

sub turn_start {
    my ($raw) = @_;
    my $session = session_of(decode_json_text($raw));
    ensure_dir() or return;
    save_turns((grep { $_->[0] ne $session } turns()), [$session, now(), 0, '']);
    drop_session_running($session);
}

sub turn_end {
    my ($raw) = @_;
    my $session = session_of(decode_json_text($raw));
    return unless -d dir();
    my @t = turns();
    my ($mine) = grep { $_->[0] eq $session } @t;
    if ($mine && ($mine->[3] // '') eq '') {
        $mine->[2] ||= 0;
        $mine->[3] = now();
        save_turns(@t);
    }
    drop_session_running($session);
}

# ---------- display ----------

sub clock { my ($t) = @_; return sprintf '%d:%02d', int($t / 60), $t % 60; }
sub span { my ($t) = @_; return $t < 60 ? "${t}s" : sprintf('%dm%02ds', int($t / 60), $t % 60); }
sub short { my ($t) = @_; return $t < 60 ? "${t}s" : clock($t); }

sub ascii_only {
    return 1 if ($ENV{MARS_ETA_ASCII} // '') eq '1';
    my $loc = $ENV{LC_ALL} || $ENV{LC_CTYPE} || $ENV{LANG} || '';
    return $loc !~ /utf-?8/i;
}

sub median {
    my @d = sort { $a <=> $b } @_;
    return $d[int((@d - 1) / 2)];
}

sub line {
    my ($show_idle) = @_;
    my $cells = 13;
    my $ascii = ascii_only();
    my $color = !defined $ENV{NO_COLOR};
    my %g = $ascii
        ? (spin => [qw(o o o o)], idle => '*', rover => 'o', behind => '.', ahead => '-')
        : (spin => ["\x{25D0}", "\x{25D3}", "\x{25D1}", "\x{25D2}"], idle => "\x{25CF}", rover => "\x{25C9}",
           behind => "\x{00B7}", ahead => "\x{2500}");
    my ($rust, $dim, $off) = $color ? ("\e[38;5;166m", "\e[2m", "\e[0m") : ('', '', '');
    my $now = now();

    # Claude Code pipes its session to the status line; the side window has a terminal on stdin.
    my $session = '';
    $session = session_of(decode_json_text(do { local $/; <STDIN> })) unless -t STDIN;

    my @running = grep {
        my @f = split /\t/, $_, -1;
        @f >= 4 && $now - $f[3] <= stale() && ($session eq '' || ($f[4] // '') eq $session)
    } read_lines('running');
    if (!@running) {
        # The status line stays out of the way between commands; the side window has nothing else to show.
        return '' unless $show_idle;
        my $out = "$rust$g{idle} mars$off  idle";
        my @t = turns();
        my ($turn) = $session ne '' ? grep { $_->[0] eq $session } @t : sort { ($b->[1] || 0) <=> ($a->[1] || 0) } @t;
        if ($turn && ($turn->[3] // '') ne '') {
            my $steps = $turn->[2] || 0;
            $out .= sprintf '  last turn %s, %d step%s', span($turn->[3] - ($turn->[1] || 0)), $steps, $steps == 1 ? '' : 's';
        }
        return $out;
    }

    my ($latest) = sort { (split /\t/, $b)[3] <=> (split /\t/, $a)[3] } @running;
    my (undef, $key, $display, $started) = split /\t/, $latest, -1;
    my $elapsed = $now - $started;
    $elapsed = 0 if $elapsed < 0;
    my $head = $rust . $g{spin}[$now % 4] . " mars$off  $display  ";

    my ($hist) = map { (split /\t/, $_, 2)[1] } grep { (split /\t/)[0] eq $key } read_lines('history');
    my @d = grep { /^\d+$/ } split ' ', $hist // '';
    if (!@d) {
        # No estimate yet: the rover sweeps back and forth so the line still shows it is working.
        my $pos = $elapsed % (2 * ($cells - 1));
        $pos = 2 * ($cells - 1) - $pos if $pos > $cells - 1;
        my $sweep = $dim . ($g{ahead} x $pos) . $off . $rust . $g{rover} . $off . $dim . ($g{ahead} x ($cells - 1 - $pos)) . $off;
        return "$head$sweep  " . clock($elapsed) . '  first run, timing it';
    }

    my $eta = median(@d) || 1;
    my $pos = int($elapsed * ($cells - 1) / $eta);
    $pos = $cells - 1 if $pos > $cells - 1;
    my $track = $dim . ($g{behind} x $pos) . $off . $rust . $g{rover} . $off . $dim . ($g{ahead} x ($cells - 1 - $pos)) . $off;
    my $tail = $elapsed <= $eta
        ? 'landing in ~' . short($eta - $elapsed)
        : '+' . short($elapsed - $eta) . ' past estimate';
    my $times = clock($elapsed) . ' / ~' . clock($eta);
    # Keep the line within 80 columns by shortening the command text, never the numbers.
    my $over = length("x mars  $display  ") + $cells + length("  $times  $tail") - 80;
    if ($over > 0) {
        $display = substr($display, 0, length($display) - $over);
        $head = $rust . $g{spin}[$now % 4] . " mars$off  $display  ";
    }
    return "$head$track  $times  $tail";
}

# ---------- installing ----------

# A hook or status line command that belongs to MARS ETA.
sub ours { my ($c) = @_; return defined $c && !ref $c && $c =~ /eta\.pl"?\s+(?:start|end|turn-start|turn-end|line)\b/; }

sub load_config {
    my ($file) = @_;
    return {} unless -e $file;
    open my $fh, '<:raw', $file or return undef;
    my $text = do { local $/; <$fh> };
    close $fh;
    return {} if $text =~ /^\s*\z/;
    # Strict on purpose: comments or trailing commas would be lost on rewrite, so such files are left alone.
    my $data = eval { JSON::PP->new->utf8->decode($text) };
    return ref $data eq 'HASH' ? $data : undef;
}

sub save_config {
    my ($file, $data, $backup_name) = @_;
    my $out = JSON::PP->new->utf8->pretty->canonical->encode($data);
    if (-e $file) {
        open my $in, '<:raw', $file or die "cannot read $file\n";
        my $old = do { local $/; <$in> };
        close $in;
        return 0 if $old eq $out;
        # Keep the file as it was before MARS first touched it; later saves never replace that copy.
        require File::Path;
        File::Path::make_path(dir() . '/backup');
        my $bak_file = dir() . "/backup/$backup_name";
        if (!-e $bak_file) {
            open my $bak, '>:raw', $bak_file or die "cannot back up $file\n";
            print $bak $old;
            close $bak or die "cannot back up $file\n";
        }
    } else {
        require File::Basename;
        require File::Path;
        File::Path::make_path(File::Basename::dirname($file));
    }
    # Write beside the file, then rename, so the agent never reads a half-written config.
    my $tmp = "$file.mars-tmp";
    open my $fh, '>:raw', $tmp or die "cannot write $file\n";
    print $fh $out;
    close $fh or do { unlink $tmp; die "cannot write $file\n" };
    rename $tmp, $file or do { unlink $tmp; die "cannot write $file\n" };
    return 1;
}

# Hook layout for agents that nest commands in matcher groups: [event, matcher or undef, eta.pl arguments].
sub grouped_hooks {
    my ($who) = @_;
    # A failed command goes to PostToolUseFailure, not PostToolUse; both must end its timing.
    return (['UserPromptSubmit', undef, 'turn-start'], ['PreToolUse', 'Bash|PowerShell', 'start --agent claude'],
            ['PostToolUse', '*', 'end --agent claude'], ['PostToolUseFailure', 'Bash|PowerShell', 'end --agent claude'],
            ['Stop', undef, 'turn-end']) if $who eq 'claude';
    return (['PreToolUse', 'Bash', 'start --agent codex'], ['PostToolUse', 'Bash', 'end --agent codex']) if $who eq 'codex';
    return (['BeforeTool', 'run_shell_command', 'start --agent gemini'],
            ['AfterTool', 'run_shell_command', 'end --agent gemini']) if $who eq 'gemini';
    return ();
}

# Cursor lists commands directly under each event, with a required "version": 1.
sub add_flat {
    my ($data, $event, $command) = @_;
    my $list = $data->{hooks}{$event} ||= [];
    return 0 if grep { ref $_ eq 'HASH' && ($_->{command} // '') eq $command } @$list;
    push @$list, { command => $command };
    return 1;
}

# Copilot denies the tool call when a pre-hook fails, so these commands can never fail.
sub copilot_file {
    my ($perl) = @_;
    my $entry = sub {
        my ($args) = @_;
        return { type => 'command', bash => "$perl $args --agent copilot 2>/dev/null || true",
                 powershell => "& $perl $args --agent copilot 2>\$null; exit 0", timeoutSec => 5 };
    };
    return { version => 1, hooks => { preToolUse => [$entry->('start')], postToolUse => [$entry->('end')] } };
}

sub add_hook {
    my ($data, $event, $matcher, $command) = @_;
    my $list = $data->{hooks}{$event} ||= [];
    for my $group (@$list) {
        return 0 if grep { ($_->{command} // '') eq $command } @{ $group->{hooks} || [] };
    }
    push @$list, { (defined $matcher ? (matcher => $matcher) : ()), hooks => [{ type => 'command', command => $command }] };
    return 1;
}

sub drop_ours {
    my ($data) = @_;
    my $hooks = $data->{hooks};
    return unless ref $hooks eq 'HASH';
    for my $event (keys %$hooks) {
        next unless ref $hooks->{$event} eq 'ARRAY';
        for my $group (@{ $hooks->{$event} }) {
            next unless ref $group eq 'HASH' && ref $group->{hooks} eq 'ARRAY';
            $group->{hooks} = [grep { !ours(ref $_ eq 'HASH' ? $_->{command} : undef) } @{ $group->{hooks} }];
        }
        $hooks->{$event} = [grep {
            !(ref $_ eq 'HASH' && ref $_->{hooks} eq 'ARRAY' && !@{ $_->{hooks} })    # emptied group
            && !(ref $_ eq 'HASH' && !exists $_->{hooks} && ours($_->{command}))      # flat entry (Cursor)
        } @{ $hooks->{$event} }];
        delete $hooks->{$event} unless @{ $hooks->{$event} };
    }
    delete $data->{hooks} unless %$hooks;
}

# merge <agent> <config file> <path to installed eta.pl>; prints what happened, exit 1 if unsafe.
sub merge {
    my ($who, $file, $pl, $perl_bin) = @_;
    my $data = load_config($file);
    if (!defined $data) {
        print "Left $file unchanged: MARS ETA only edits plain JSON, and this file is not valid JSON or has comments.\n";
        return 1;
    }
    # An absolute perl path: on Windows, agents that start hooks from cmd or PowerShell have no perl on PATH.
    my $perl = qq{"} . ($perl_bin // 'perl') . qq{" "$pl"};
    # Re-adding from scratch moves hooks from an older MARS version to the current events and matchers.
    drop_ours($data) unless $who eq 'copilot';
    if ($who eq 'copilot') {
        # MARS owns this file outright, so it is written whole.
        $data = copilot_file($perl);
    } elsif ($who eq 'cursor') {
        $data->{version} //= 1;
        add_flat($data, 'beforeShellExecution', "$perl start --agent cursor");
        add_flat($data, 'afterShellExecution', "$perl end --agent cursor");
    } elsif ($who eq 'codex' || $who eq 'gemini') {
        add_hook($data, $_->[0], $_->[1], "$perl $_->[2]") for grouped_hooks($who);
    } elsif ($who eq 'claude') {
        add_hook($data, $_->[0], $_->[1], "$perl $_->[2]") for grouped_hooks($who);
        my $line = "$perl line";
        if (!exists $data->{statusLine}) {
            $data->{statusLine} = { type => 'command', command => $line, refreshInterval => 1 };
        } elsif (!ours(ref $data->{statusLine} eq 'HASH' ? $data->{statusLine}{command} : undef)) {
            print "You already have a status line, so it was left as is. To show MARS ETA in it, have your script print the output of:\n  $line\n";
        }
    } else {
        print "Unknown agent '$who'.\n";
        return 1;
    }
    save_config($file, $data, "$who-" . (File::Spec->splitpath($file))[2]);
    return 0;
}

sub unmerge {
    my ($who, $file) = @_;
    return 0 unless -e $file;
    if ($who eq 'copilot') { unlink $file or die "cannot remove $file\n"; return 0; }
    my $data = load_config($file);
    if (!defined $data) { print "Left $file unchanged: it is not valid JSON or has comments.\n"; return 1; }
    drop_ours($data);
    delete $data->{statusLine} if ref $data->{statusLine} eq 'HASH' && ours($data->{statusLine}{command});
    save_config($file, $data, "$who-" . (File::Spec->splitpath($file))[2]);
    return 0;
}
