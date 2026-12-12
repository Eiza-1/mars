#!/usr/bin/env perl
# MARS ETA engine. Hooks call this directly: one perl process per hook keeps each call
# near 100 ms even on Windows, where every extra program start is expensive.
# Core perl only (JSON::PP), so it runs wherever Git for Windows does.
#
# Hook subcommands read the payload on stdin, print nothing, and always exit 0:
#   perl eta.pl start --agent <a>     a tool call is about to run
#   perl eta.pl end --agent <a>       a tool call finished
#   perl eta.pl turn-start            the user sent a prompt (Claude Code)
#   perl eta.pl turn-end              the agent finished its turn (Claude Code)
# Helpers:
#   perl eta.pl extract <agent>       payload on stdin -> "id<TAB>command" for shell tools
#   perl eta.pl key <command>         command key used to group runs
#   perl eta.pl display <command> [description]  short label for what the command does
#   perl eta.pl line [--idle]         the progress line while the agent works and for a minute after;
#                                     --idle shows "idle" and the last turn instead of nothing (side window)
# Agents: claude codex gemini copilot cursor. Data: $MARS_ETA_DIR, default ~/.mars/eta.
use strict;
use warnings;
use JSON::PP;
use File::Spec;
use Fcntl qw(:flock);

# ---------- labels ----------

# What well-known commands do, most significant first: a chain that tests and then pushes is a push.
# Minor ones only name a command when the agent gave no description of its own.
my $RUN = qr/(?:npm|pnpm|yarn|bun)(?: run)?/;
my @MAJOR = (
    [qr/^gh release (?:create|edit|upload)/ => 'Publishing the release'],
    [qr/^(?:vercel|netlify|wrangler|firebase|flyctl|fly)\b.*\bdeploy|^$RUN deploy|^vercel\b/ => 'Deploying'],
    [qr/^git push/ => 'Pushing to the remote'],
    [qr/^git commit/ => 'Committing changes'],
    [qr/^$RUN test|^(?:npx |pnpm exec |bunx )?(?:jest|vitest|mocha|playwright|cypress)\b|^(?:pytest|rspec|phpunit|tox)\b/ => 'Running tests'],
    [qr/^(?:cargo|go|dotnet|mvn|gradle|gradlew|make|deno|flutter|swift|rake) test\b|^python3? -m (?:pytest|unittest)\b|^(?:ba)?sh \S*tests?\b\S*/ => 'Running tests'],
    [qr/^$RUN build|^(?:cargo|go|dotnet|docker|gradle|gradlew|flutter|swift|vite|next) (?:compose )?build\b|^(?:make|cmake|msbuild)\b/ => 'Building the project'],
    [qr/^$RUN (?:lint|typecheck|check)|^(?:npx )?(?:eslint|prettier|tsc|stylelint|biome)\b|^(?:ruff|flake8|mypy|shellcheck)\b|^cargo (?:clippy|check|fmt)\b/ => 'Checking the code'],
    [qr/^(?:npm|pnpm|yarn|bun) (?:i|ci|install|add)\b|^yarn$|^(?:python3? -m )?pip3? install|^(?:cargo|brew|apt|apt-get|winget|choco|gem|go) (?:add|install|get)\b/ => 'Installing packages'],
    [qr/^$RUN (?:dev|start|preview)\b/ => 'Starting the app'],
    [qr/preflight\.sh\b/ => 'Scanning for secrets'],
    [qr/^gh run\b/ => 'Checking the pipeline'],
    [qr/^gh pr\b/ => 'Checking the pull request'],
    [qr/^git clone/ => 'Downloading the repo'],
    [qr/^git (?:pull|fetch)/ => 'Getting the latest changes'],
    [qr/^git (?:merge|rebase|cherry-pick)/ => 'Combining changes'],
    [qr/^git revert/ => 'Reverting a commit'],
);
my @MINOR = (
    [qr/^git add/ => 'Staging changes'],
    [qr/^git (?:checkout|switch)/ => 'Switching branches'],
    [qr/^git\b/ => 'Checking git'],
    [qr/^gh\b/ => 'Checking GitHub'],
    [qr/^docker\b/ => 'Working with Docker'],
    [qr/^(?:curl|wget|Invoke-WebRequest)\b/ => 'Fetching from the web'],
    [qr/^(?:grep|rg|Select-String)\b/ => 'Searching the code'],
    [qr/^(?:sed|perl) -\S*i/ => 'Editing files'],
    [qr/^(?:cat|head|tail|sed|less|wc|jq|awk|diff|Get-Content)\b/ => 'Reading files'],
    [qr/^(?:ls|find|tree|stat|du|Get-ChildItem)\b/ => 'Looking through files'],
    [qr/^(?:cp|mv|tar|unzip|zip|Copy-Item|Move-Item)\b/ => 'Moving files'],
    [qr/^(?:rm|Remove-Item)\b/ => 'Deleting files'],
    [qr/^mkdir\b/ => 'Creating folders'],
);

# Claude Code's other tools.
my %TOOL = (
    Grep => 'Searching the code', Glob => 'Finding files', WebSearch => 'Searching the web', WebFetch => 'Reading a web page',
    Agent => 'Running a helper agent', Task => 'Running a helper agent', Skill => 'Loading a skill', ToolSearch => 'Finding a tool',
    AskUserQuestion => 'Waiting for your answer', ExitPlanMode => 'Waiting for your approval', TodoWrite => 'Updating the task list',
    TaskCreate => 'Updating the task list', TaskUpdate => 'Updating the task list',
);

# ---------- commands ----------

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
        my $lock = lock_data();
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
    print "$id\t", $cmd =~ s/\n+/ /gr, "\n" if defined $cmd;
    exit 0;
}
if ($sub eq 'key' || $sub eq 'display') {
    my ($text, $about) = map { decode_bytes($_ // '') } @rest[0, 1];
    print(($sub eq 'key' ? key_of($text) : display_of($text, $about)), "\n");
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

# Parallel tool calls run their hooks at the same time, and each one rewrites a data file.
# Waits two seconds at most, so a stuck process can delay a hook but never hang it.
sub lock_data {
    return undef unless -d dir();
    open my $fh, '>>', dir() . '/.lock' or return undef;
    for (1 .. 100) {
        return $fh if flock $fh, LOCK_EX | LOCK_NB;
        select undef, undef, undef, 0.02;
    }
    return $fh;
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

# Returns (id, command, the agent's own description) for a shell tool call, or () for anything else.
sub extract {
    my ($who, $raw) = @_;
    my $in = ref $raw ? $raw : decode_json_text($raw);
    return () unless $in;
    my ($id, $command) = ('', '');
    my $about = ref $in->{tool_input} eq 'HASH' ? str($in->{tool_input}{description}) : '';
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
        $about = str($args->{description}) if ref $args eq 'HASH';
    } elsif ($who eq 'cursor') {
        $command = str($in->{command});
    } else {
        return ();
    }
    $id =~ s/[\t\r\n]+/ /g;
    for ($command) { s/\r//g; s/\t+/ /g; s/^\s+|\s+$//g; }    # newlines separate commands, so they stay
    return () if $command eq '';
    return ($id, $command, $about);
}

# The commands in a shell line, without heredoc bodies, setup steps, env assignments or redirections.
sub steps_of {
    my ($text) = @_;
    my (@kept, $until);
    for my $l (split /\r?\n/, $text =~ s/\\\r?\n/ /gr) {
        if (defined $until) { undef $until if $l =~ /^\s*\Q$until\E\s*$/; next; }
        next if $l =~ /^\s*#/;
        $until = $1 if $l =~ s/<<-?\s*["']?(\w+)["']?//;
        push @kept, $l;
    }
    $text = join "\n", @kept;
    my @parts = ('');
    while ($text =~ /\G('[^']*'|"(?:[^"\\]|\\.)*"|\\.|&&|\|\|?|[;\n]|.)/gs) {
        my $tok = $1;
        if ($tok =~ /^(?:&&|\|\|?|[;\n])$/) { push @parts, ''; } else { $parts[-1] .= $tok; }
    }
    my @steps;
    for (@parts) {
        s/\d*&?>>?\s*(?:&\d|"[^"]*"|\S+)|<\s*\S+//g;
        s/^\s+|\s+$//g;
        1 while s/^(?:do|then|else|if|while|until|!|\{|\(|sudo|time|nohup|command|exec|env|&|timeout(?:\s+-\S+)*\s+\S+)(?:\s+|$)//
            || s/^[A-Za-z_]\w*=(?:"(?:[^"\\]|\\.)*"|'[^']*'|\$\([^)]*\)|\S*)(?:\s+|$)//;
        # Name the program, not where it is installed.
        s/^"([^"]+)"|^'([^']+)'|^(\S+)/defined $1 ? $1 : defined $2 ? $2 : $3/e;
        s{^(?:[A-Za-z]:)?[^\s"']*[/\\](?=[^/\\\s])}{} unless s{^(?:[A-Za-z]:|\.{0,2})?[/\\][^"']*[/\\]([^/\\"']+?\.exe)\b}{$1}i;
        s/^([\w.+-]+)\.(?:exe|cmd)\b/$1/i;
        s/^git(?:\s+(?:-[Cc]\s+(?:"[^"]*"|\S+)|--no-pager))+/git/;
        next if $_ eq '' || /^(?:cd|export|set|shopt|unset|local|echo|printf|true|false|source|\.|trap|exit|sleep|pushd|popd|read|test|\[+|pwd|date|for|case|esac|done|fi|wait|\}|\)|\$\w*)(?:\s|;|$)/;
        push @steps, $_;
    }
    return @steps;
}

sub name_in {
    my ($table, @steps) = @_;
    for my $row (@$table) {
        for (@steps) { return $row->[1] if $_ =~ $row->[0]; }
    }
    return '';
}

# Groups runs that should take about as long: the first words of each major step, or of the first
# step when none is major. Empty for inline scripts, which are different every time.
sub key_of {
    my @steps = steps_of($_[0]);
    my @major = grep { name_in(\@MAJOR, $_) ne '' } @steps;
    @major = @steps[0 .. 0] if !@major && @steps;
    my (@keys, %seen);
    for (@major) {
        next if /^(?:python3?|node|perl|ruby|bash|sh|powershell|pwsh)(?:\s+-(?:c|e|Command)?(?:\s|$)|$)/;
        my @w = split ' ';
        my $key = join ' ', grep { defined } @w[0 .. ((($w[1] // '') =~ /^(?:run|exec)$/) ? 2 : 1)];
        push @keys, $key unless $seen{$key}++;
    }
    return join ' + ', @keys > 3 ? @keys[0 .. 2] : @keys;
}

# Cut at a word, and not just after one that leaves the phrase hanging.
sub shorten {
    my ($text, $max) = @_;
    $text =~ s/[\x00-\x1f\x7f]+/ /g;
    $text =~ s/^\s+|\s+$//g;
    return $text if length $text <= $max;
    my $cut = substr $text, 0, $max + 1;
    $cut =~ s/\s+\S*$// or return substr $text, 0, $max;
    1 while $cut =~ s/\s+(?:a|an|the|and|or|of|to|in|on|at|by|for|from|with|after|before|into|as|that)$//i;
    return $cut;
}

# A short notice of the operation. Never the raw command: it is hard to read and can hold private values.
sub display_of {
    my ($command, $about) = @_;
    my @steps = steps_of($command);
    my $name = name_in(\@MAJOR, @steps);
    return $name if $name ne '';
    my ($clause) = split /[,;:(]\s*|\.\s/, $about // '';
    $clause = shorten($clause // '', 28);
    return $clause if $clause ne '';
    $name = name_in(\@MINOR, @steps);
    return $name if $name ne '';
    my ($program) = ($steps[0] // '') =~ /^([\w.+-]+)/;
    return defined $program ? shorten("Running $program", 28) : 'Running a command';
}

# The same kind of notice for Claude Code's other tools. File names only, never paths or contents.
sub tool_label {
    my ($in) = @_;
    my $tool = str($in->{tool_name});
    return '' if $tool eq '';
    my $args = ref $in->{tool_input} eq 'HASH' ? $in->{tool_input} : {};
    if ($tool =~ /^(Read|Edit|MultiEdit|Write|NotebookEdit)$/) {
        my ($name) = (str($args->{file_path}) || str($args->{notebook_path})) =~ m{([^/\\]+)$};
        return ($tool eq 'Read' ? 'Reading ' : $tool eq 'Write' ? 'Writing ' : 'Editing ') . shorten($name // 'a file', 24);
    }
    return 'Starting a background job' if $args->{run_in_background} && $tool =~ /^(?:Bash|PowerShell)$/;
    return $TOOL{$tool} if $TOOL{$tool};
    if ($tool =~ /^mcp__(.+?)__/) {
        my $server = $1 =~ s/^(?:claude_ai|plugin_[^_]+)_//r =~ s/[_-]+/ /gr;
        return shorten("Using $server", 28);
    }
    return shorten("Using $tool", 28);
}

# ---------- hooks ----------

# running: id, key, label, start, session. An empty key means no timing is kept for it.
# Entries past stale() are dropped on the next start.
sub hook_start {
    my ($raw) = @_;
    my $in = decode_json_text($raw) or return;
    my ($id, $cmd, $about) = extract($agent, $in);
    my $label = defined $cmd ? display_of($cmd, $about) : $agent eq 'claude' ? tool_label($in) : '';
    return if $label eq '';
    $id = str($in->{tool_use_id}) =~ s/[\t\r\n]+/ /gr unless defined $cmd;
    ensure_dir() or return;
    my $now = now();
    reopen_turn(session_of($in), $now) if $agent eq 'claude' && str($in->{agent_id}) eq '';
    my @live = grep { my @f = split /\t/, $_, -1; @f >= 4 && $now - $f[3] <= stale() } read_lines('running');
    write_lines('running', @live, join("\t", $id, defined $cmd ? key_of($cmd) : '', $label, $now, session_of($in)));
}

# turn: one line per session: session, start, steps, end (empty while the turn runs).
sub turns { return map { [(split /\t/, $_, -1)[0 .. 3]] } read_lines('turn'); }
sub save_turns { write_lines('turn', map { join "\t", map { $_ // '' } @$_ } @_); }

# A finished background job wakes the agent without a prompt, so its next tool call starts a new turn.
# A helper agent still working after the turn does not count.
sub reopen_turn {
    my ($session, $now) = @_;
    my @t = turns();
    my ($mine) = grep { $_->[0] eq $session } @t;
    return if $mine && ($mine->[3] // '') eq '';
    save_turns((grep { $_->[0] ne $session } @t), [$session, $now, 0, '']);
}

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
    my ($id, $cmd) = extract($agent, $in);
    return unless defined $cmd || $agent eq 'claude';
    $id = str($in->{tool_use_id}) =~ s/[\t\r\n]+/ /gr unless defined $cmd;
    my $ran = defined $cmd ? key_of($cmd) : '';
    my @running = read_lines('running');
    # Pair by tool id when the agent sends one, otherwise by the kind of command.
    my ($match) = reverse grep {
        my @f = split /\t/, $_, -1;
        $id ne '' ? $f[0] eq $id : ($f[0] eq '' && $f[1] eq $ran && ($f[4] // '') eq $session);
    } @running;
    return unless defined $match;
    my (undef, $key, undef, $started) = split /\t/, $match, -1;
    my $dur = now() - $started;
    $dur = 0 if $dur < 0;
    my $removed = 0;
    write_lines('running', grep { $removed || $_ ne $match ? 1 : !($removed = 1) } @running);
    return if $key eq '';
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
    # Sessions that ended a week ago are never shown again.
    my $now = now();
    save_turns((grep { $_->[0] ne $session && $now - ($_->[1] || 0) < 7 * 86400 } turns()), [$session, $now, 0, '']);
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
    my @t = turns();
    my ($turn) = $session ne '' ? grep { $_->[0] eq $session } @t : sort { ($b->[1] || 0) <=> ($a->[1] || 0) } @t;
    my $steps = $turn ? ($turn->[2] || 0) . ' step' . (($turn->[2] || 0) == 1 ? '' : 's') : '';
    my $open = $turn && ($turn->[3] // '') eq '' && $now - ($turn->[1] || 0) <= stale();
    my $progress = $open ? 'turn ' . clock($now - $turn->[1]) . ", $steps" : '';
    if (!@running) {
        return "$rust$g{spin}[$now % 4] mars$off  Thinking  $progress" if $progress ne '';
        my $last = $turn && ($turn->[3] // '') ne ''
            ? "  last turn " . span($turn->[3] - ($turn->[1] || 0)) . ", $steps" : '';
        return "$rust$g{idle} mars$off  idle$last" if $show_idle;
        # The status line reports the finished turn for a minute, then stays out of the way.
        return $last ne '' && $now - $turn->[3] <= 60 ? "$rust$g{idle} mars$off$last" : '';
    }

    my ($latest) = sort { (split /\t/, $b)[3] <=> (split /\t/, $a)[3] } @running;
    my (undef, $key, $display, $started) = split /\t/, $latest, -1;
    my $elapsed = $now - $started;
    $elapsed = 0 if $elapsed < 0;
    my $head = $rust . $g{spin}[$now % 4] . " mars$off  $display  ";

    return $head . clock($elapsed) . ($progress ne '' ? "  $progress" : '') if $key eq '';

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

# Claude Code 2.1.335 added the Interrupt event. eta.sh passes the installed version.
sub knows_interrupt {
    my ($x, $y, $z) = ($ENV{MARS_ETA_CLAUDE_VERSION} // '') =~ /(\d+)\.(\d+)\.(\d+)/ or return 0;
    return $x * 1e6 + $y * 1e3 + $z >= 2_001_335;
}

# Hook layout for agents that nest commands in matcher groups: [event, matcher or undef, eta.pl arguments].
sub grouped_hooks {
    my ($who) = @_;
    # A failed call goes to PostToolUseFailure, not PostToolUse; both must end its timing.
    return (['UserPromptSubmit', undef, 'turn-start'], ['PreToolUse', '*', 'start --agent claude'],
            ['PostToolUse', '*', 'end --agent claude'], ['PostToolUseFailure', '*', 'end --agent claude'],
            ['Stop', undef, 'turn-end'],
            # Esc and API errors skip Stop. Older versions warn about events they do not know.
            (knows_interrupt() ? (['Interrupt', undef, 'turn-end'], ['StopFailure', undef, 'turn-end']) : ())) if $who eq 'claude';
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
    # Loaded through do, because perl exits 2 when a script is missing, and agents read exit 2 as
    # "block this and show the error to the model". This way a lost eta.pl costs nothing.
    my $perl = qq{"} . ($perl_bin // 'perl') . qq{" -e "do shift; exit 0" "$pl"};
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
        my $current = ref $data->{statusLine} eq 'HASH' ? $data->{statusLine}{command} : undef;
        if (!exists $data->{statusLine} || ours($current)) {
            $data->{statusLine} = { type => 'command', command => $line, refreshInterval => 1 };
        } else {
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
