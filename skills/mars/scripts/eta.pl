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
        elsif ($sub eq 'turn-start') { turn_start() }
        else { turn_end() }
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
print STDERR "Usage: eta.pl start|end|turn-start|turn-end [--agent <a>] | extract <a> | key <cmd> | display <cmd>\n";
exit 2;

# ---------- data ----------

sub dir { return $ENV{MARS_ETA_DIR} || (($ENV{HOME} || $ENV{USERPROFILE} || '.') . '/.mars/eta'); }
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
    my $in = decode_json_text($raw) or return ();
    my ($id, $command) = ('', '');
    if ($who eq 'claude' || $who eq 'codex') {
        return () unless str($in->{tool_name}) eq 'Bash';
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

sub display_of { return substr(($_[0] =~ s/[\t\r\n]/ /gr), 0, 24); }

# ---------- hooks ----------

sub hook_start {
    my ($raw) = @_;
    my ($id, $cmd) = extract($agent, $raw) or return;
    ensure_dir() or return;
    write_lines('running', read_lines('running'), join("\t", $id, key_of($cmd), display_of($cmd), now()));
}

sub add_step {
    my ($turn) = read_lines('turn');
    return unless defined $turn;
    my ($start, $steps, $end) = split /\t/, $turn, -1;
    return if defined $end && $end ne '';
    write_lines('turn', join("\t", $start, ($steps || 0) + 1, ''));
}

sub hook_end {
    my ($raw) = @_;
    decode_json_text($raw) or return;
    return unless -d dir();
    add_step();
    my ($id, $cmd) = extract($agent, $raw) or return;
    my $display = display_of($cmd);
    my @running = read_lines('running');
    # Pair by tool id when the agent sends one, otherwise by the command text.
    my ($match) = reverse grep {
        my @f = split /\t/, $_, -1;
        $id ne '' ? $f[0] eq $id : ($f[0] eq '' && $f[2] eq $display);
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
    ensure_dir() or return;
    write_lines('turn', join("\t", now(), 0, ''));
}

sub turn_end {
    my ($turn) = read_lines('turn');
    return unless defined $turn;
    my ($start, $steps, $end) = split /\t/, $turn, -1;
    return if defined $end && $end ne '';
    write_lines('turn', join("\t", $start, $steps || 0, now()));
}
