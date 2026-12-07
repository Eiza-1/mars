#!/usr/bin/env bash
# Tests for skills/mars/scripts/eta.sh. Run from the repo root: bash tests/eta.test.sh
# Hook payload fixtures follow each agent's official hook docs (checked 2026-12-03):
#   Claude Code  https://code.claude.com/docs/en/hooks
#   Codex        https://learn.chatgpt.com/docs/hooks
#   Gemini CLI   https://geminicli.com/docs/hooks/reference/
#   Copilot CLI  https://docs.github.com/en/copilot/reference/hooks-reference
#   Cursor       https://cursor.com/docs/agent/hooks

set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
ETA="$ROOT/skills/mars/scripts/eta.sh"
FIX="$ROOT/tests/fixtures/eta"
AGENTS="claude codex gemini copilot cursor"
passed=0
failed=0

# shellcheck source=/dev/null
. "$ETA"

fail() { echo "FAIL $current: $*"; failed=$((failed + 1)); }
eq() { [ "$1" = "$2" ] || fail "expected [$2] got [$1]"; }

fresh() {
  MARS_ETA_DIR=$(mktemp -d)
  export MARS_ETA_DIR
}

run() { bash "$ETA" "$@"; }

file() { cat "$MARS_ETA_DIR/$1" 2>/dev/null; }

# ---------- Task 2: recording ----------

test_key_rules() {
  eq "$(eta_key 'npm test -- --watch')" "npm test"
  eq "$(eta_key 'FOO=1 BAR=2 git push origin main')" "git push"
  eq "$(eta_key 'cd app && npm run build')" "npm run build"
  eq "$(eta_key 'pnpm exec vitest run')" "pnpm exec vitest"
}

test_display_flattens() {
  eq "$(eta_display $'echo "a\tb"\necho c')" 'echo "a b"'
  eq "$(eta_display 'npm run build:production -- --verbose --stats')" "npm run build:production"
}

test_display_shows_the_command_only() {
  eq "$(eta_display $'git commit -q -F - <<\'EOF\'\nFix the login redirect\nEOF')" "git commit -q -F -"
  eq "$(eta_display 'npm test 2>&1 | tail -n 30')" "npm test"
  eq "$(eta_display 'cd app && FOO=1 npm run build')" "npm run build"
  eq "$(eta_display 'npm test; echo done')" "npm test"
}

test_display_cuts_at_a_word() {
  eq "$(eta_display 'pytest tests/integration/test_payments.py -q')" "pytest"
  eq "$(eta_display 'docker compose up --build --detach')" "docker compose up"
  eq "$(eta_display './node_modules/.bin/some-very-long-tool-name')" "./node_modules/.bin/some"
}

test_each_agent_records_history() {
  for a in $AGENTS; do
    fresh
    MARS_ETA_NOW=1000 run start --agent "$a" < "$FIX/$a-pre.json"
    MARS_ETA_NOW=1042 run end --agent "$a" < "$FIX/$a-post.json"
    eq "$(file history)" "npm test	42"
    eq "$(file running)" ""
  done
}

test_history_keeps_last_five() {
  fresh
  t=0
  for d in 10 20 30 40 50 60; do
    MARS_ETA_NOW=$t run start --agent claude < "$FIX/claude-pre.json"
    t=$((t + d))
    MARS_ETA_NOW=$t run end --agent claude < "$FIX/claude-post.json"
  done
  eq "$(file history)" "npm test	20 30 40 50 60"
}

test_garbage_input_is_silent() {
  fresh
  printf 'npm test\t5\n' > "$MARS_ETA_DIR/history"
  for input in '' 'not json' '{"tool_name":'; do
    for sub in start end turn-start turn-end; do
      out=$(printf '%s' "$input" | run "$sub" --agent claude 2>&1)
      code=$?
      eq "$out" ""
      eq "$code" "0"
    done
  done
  eq "$(file history)" "npm test	5"
}

test_end_without_start() {
  fresh
  printf %s '{"session_id":"abc123"}' | MARS_ETA_NOW=0 run turn-start
  MARS_ETA_NOW=5 run end --agent claude < "$FIX/claude-post.json"
  eq "$(file history)" ""
  eq "$(file turn)" "abc123	0	1	"
}

test_non_shell_tool_counts_step() {
  fresh
  printf %s '{"session_id":"abc123"}' | MARS_ETA_NOW=0 run turn-start
  printf '%s' '{"session_id":"abc123","hook_event_name":"PostToolUse","tool_name":"Read","tool_input":{"file_path":"/a"},"tool_use_id":"x"}' \
    | MARS_ETA_NOW=3 run end --agent claude
  eq "$(file turn)" "abc123	0	1	"
  eq "$(file history)" ""
}

test_turn_start_and_end() {
  fresh
  printf %s '{"session_id":"abc123"}' | MARS_ETA_NOW=100 run turn-start
  eq "$(file turn)" "abc123	100	0	"
  MARS_ETA_NOW=110 run end --agent claude < "$FIX/claude-post.json"
  MARS_ETA_NOW=120 run end --agent claude < "$FIX/claude-post.json"
  printf %s '{"session_id":"abc123"}' | MARS_ETA_NOW=300 run turn-end
  eq "$(file turn)" "abc123	100	2	300"
}

test_unwritable_dir_is_silent() {
  out=$(MARS_ETA_DIR=/nonexistent/mars-eta-test run start --agent claude < "$FIX/claude-pre.json" 2>&1)
  code=$?
  eq "$out" ""
  eq "$code" "0"
}

# ---------- Task 3: drawing ----------

# line NOW: render with fixed clock, no colour, UTF-8 glyphs.
line() { MARS_ETA_NOW=$1 NO_COLOR=1 LANG=C.UTF-8 LC_ALL= LC_CTYPE= run line < /dev/null; }
idle_line() { MARS_ETA_NOW=$1 NO_COLOR=1 LANG=C.UTF-8 LC_ALL= LC_CTYPE= run line --idle < /dev/null; }
running_at() { printf '\t%s\t%s\t%s\n' "$1" "$2" "$3" >> "$MARS_ETA_DIR/running"; }

test_line_running_with_history() {
  fresh
  printf 'npm test\t60 70 80\n' > "$MARS_ETA_DIR/history"
  running_at "npm test" "npm test" 958
  eq "$(line 1000)" "◐ mars  npm test  ·······◉─────  0:42 / ~1:10  landing in ~28s"
}

test_line_past_estimate() {
  fresh
  printf 'npm run build\t80\n' > "$MARS_ETA_DIR/history"
  running_at "npm run build" "npm run build" 911
  eq "$(line 1002)" "◑ mars  npm run build  ············◉  1:31 / ~1:20  +11s past estimate"
}

test_line_first_run() {
  fresh
  running_at "cargo build" "cargo build" 994
  eq "$(line 1003)" "◒ mars  cargo build  ─────────◉───  0:09  first run, timing it"
  eq "$(line 1006)" "◑ mars  cargo build  ────────────◉  0:12  first run, timing it"
  eq "$(line 1010)" "◑ mars  cargo build  ────────◉────  0:16  first run, timing it"
}

test_line_idle_with_turn() {
  fresh
  printf '\t100\t14\t292\n' > "$MARS_ETA_DIR/turn"
  eq "$(idle_line 1000)" "● mars  idle  last turn 3m12s, 14 steps"
}

test_line_idle_empty() {
  fresh
  eq "$(idle_line 1000)" "● mars  idle"
}

test_line_ignores_stale() {
  fresh
  running_at "npm test" "npm test" $((100000 - 6 * 3600 - 1))
  eq "$(idle_line 100000)" "● mars  idle"
  eq "$(line 100000)" ""
}

test_status_line_blank_when_idle() {
  fresh
  printf '\t100\t14\t292\n' > "$MARS_ETA_DIR/turn"
  eq "$(line 1000)" ""
  running_at "npm test" "npm test" 995
  case "$(line 1000)" in *"npm test"*) ;; *) fail "no line while busy" ;; esac
}

test_line_ascii() {
  fresh
  printf 'npm test\t60 70 80\n' > "$MARS_ETA_DIR/history"
  running_at "npm test" "npm test" 958
  eq "$(MARS_ETA_ASCII=1 line 1000)" "o mars  npm test  .......o-----  0:42 / ~1:10  landing in ~28s"
}

test_line_is_one_line() {
  fresh
  printf 'npm test\t60\n' > "$MARS_ETA_DIR/history"
  running_at "npm test" "npm test" 990
  eq "$(line 1000 | wc -l | tr -d ' ')" "1"
  rm -f "$MARS_ETA_DIR/running"
  eq "$(idle_line 1000 | wc -l | tr -d ' ')" "1"
}

test_line_fits_80_columns() {
  fresh
  printf 'npm run build:production\t80\n' > "$MARS_ETA_DIR/history"
  running_at "npm run build:production" "npm run build:production" 855
  out=$(line 1000)
  [ "${#out}" -le 80 ] || fail "line is ${#out} columns: [$out]"
  case "$out" in *"+1:05 past estimate") ;; *) fail "tail cut: [$out]" ;; esac
}

test_line_colour_by_default() {
  fresh
  out=$(MARS_ETA_NOW=1000 LANG=C.UTF-8 run line --idle < /dev/null)
  case "$out" in *$'\033[38;5;166m'*) ;; *) fail "no rust colour code in [$out]" ;; esac
}

# ---------- Task 4: on / off for Claude Code ----------

claude_home() {
  fresh
  CLAUDE_CONFIG_DIR=$(mktemp -d)
  export CLAUDE_CONFIG_DIR
  SETTINGS="$CLAUDE_CONFIG_DIR/settings.json"
}

# json PATH: print a value from settings.json, e.g. json '$d->{statusLine}{command}'
json() { perl -MJSON::PP -e 'local $/; my $d = decode_json(<STDIN>); my $v = eval $ARGV[0]; print ref $v ? JSON::PP->new->canonical->encode($v) : ($v // "")' "$1" < "$SETTINGS"; }

mars_hooks() { json 'join ",", map { my $e = $_; map { "$e:" . ($_->{matcher} // "") } grep { grep { $_->{command} =~ /eta\.pl/ } @{$_->{hooks}} } @{$d->{hooks}{$e}} } sort keys %{$d->{hooks}}'; }

test_on_fresh_settings() {
  claude_home
  out=$(run on 2>&1); code=$?
  eq "$code" "0"
  eq "$(mars_hooks)" "PostToolUse:*,PostToolUseFailure:Bash|PowerShell,PreToolUse:Bash|PowerShell,Stop:,UserPromptSubmit:"
  case "$(json '$d->{statusLine}{command}')" in *eta.pl*line) ;; *) fail "statusLine not set" ;; esac
  eq "$(json '$d->{statusLine}{refreshInterval}')" "1"
  [ -f "$MARS_ETA_DIR/eta.pl" ] && [ -f "$MARS_ETA_DIR/eta.sh" ] || fail "scripts not copied"
  case "$out" in *"new session"*) ;; *) fail "no restart hint: $out" ;; esac
}

test_on_keeps_user_values() {
  claude_home
  printf '%s' '{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}' > "$SETTINGS"
  run on > /dev/null
  eq "$(json '$d->{model}')" "opus"
  eq "$(json 'scalar @{$d->{hooks}{Stop}}')" "2"
  eq "$(json '$d->{hooks}{Stop}[0]{hooks}[0]{command}')" "say done"
}

test_on_existing_statusline() {
  claude_home
  printf '%s' '{"statusLine":{"type":"command","command":"my-line.sh"}}' > "$SETTINGS"
  out=$(run on 2>&1)
  eq "$(json '$d->{statusLine}{command}')" "my-line.sh"
  case "$out" in *'eta.pl" line'*) ;; *) fail "no hint to add the line: $out" ;; esac
  eq "$(mars_hooks)" "PostToolUse:*,PostToolUseFailure:Bash|PowerShell,PreToolUse:Bash|PowerShell,Stop:,UserPromptSubmit:"
}

test_on_twice_adds_nothing() {
  claude_home
  run on > /dev/null
  first=$(cat "$SETTINGS")
  run on > /dev/null
  eq "$(cat "$SETTINGS")" "$first"
}

test_on_invalid_json() {
  claude_home
  printf '{oops' > "$SETTINGS"
  out=$(run on 2>&1); code=$?
  eq "$code" "1"
  eq "$(cat "$SETTINGS")" "{oops"
  case "$out" in *settings.json*) ;; *) fail "message does not name the file: $out" ;; esac
}

test_off_removes_only_mars() {
  claude_home
  printf '%s' '{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}' > "$SETTINGS"
  run on > /dev/null
  run off > /dev/null
  eq "$(mars_hooks)" ""
  eq "$(json '$d->{hooks}{Stop}[0]{hooks}[0]{command}')" "say done"
  eq "$(json 'join ",", sort keys %{$d->{hooks}}')" "Stop"
  eq "$(json 'exists $d->{statusLine} ? "yes" : "no"')" "no"
  eq "$(json '$d->{model}')" "opus"
}

test_off_keeps_data() {
  claude_home
  run on > /dev/null
  printf 'npm test\t5\n' > "$MARS_ETA_DIR/history"
  run off > /dev/null
  eq "$(file history)" "npm test	5"
}

# ---------- Task 5: on / off for other agents ----------

agent_home() {
  fresh
  HOME=$(mktemp -d)
  export HOME
  unset CODEX_HOME COPILOT_HOME
}

config_of() {
  case "$1" in
    codex) echo "$HOME/.codex/hooks.json" ;;
    gemini) echo "$HOME/.gemini/settings.json" ;;
    copilot) echo "$HOME/.copilot/hooks/mars-eta.json" ;;
    cursor) echo "$HOME/.cursor/hooks.json" ;;
  esac
}

# Events that hold a MARS command, as "event:matcher" (matcher empty for flat entries).
mars_events() {
  perl -MJSON::PP -e '
    local $/; my $d = decode_json(<STDIN>); my @out;
    for my $e (sort keys %{$d->{hooks}}) {
      for my $g (@{$d->{hooks}{$e}}) {
        my @h = ref $g->{hooks} eq "ARRAY" ? @{$g->{hooks}} : ($g);
        push @out, "$e:" . ($g->{matcher} // "") if grep { ($_->{command} // $_->{bash} // "") =~ /eta\.pl/ } @h;
      }
    }
    print join ",", @out' < "$1"
}

expected_events() {
  case "$1" in
    codex) echo "PostToolUse:Bash,PreToolUse:Bash" ;;
    gemini) echo "AfterTool:run_shell_command,BeforeTool:run_shell_command" ;;
    copilot) echo "postToolUse:,preToolUse:" ;;
    cursor) echo "afterShellExecution:,beforeShellExecution:" ;;
  esac
}

test_other_agents_on_fresh() {
  for a in codex gemini copilot cursor; do
    agent_home
    out=$(run on --agent "$a" 2>&1); code=$?
    eq "$code" "0"
    eq "$(mars_events "$(config_of "$a")")" "$(expected_events "$a")"
    case "$out" in *"eta.sh\" watch"*) ;; *) fail "$a: no watch hint: $out" ;; esac
  done
}

test_other_agents_on_twice_and_off() {
  for a in codex gemini cursor; do
    agent_home
    f=$(config_of "$a")
    mkdir -p "$(dirname "$f")"
    case "$a" in
      cursor) printf '%s' '{"version":1,"hooks":{"afterFileEdit":[{"command":"./fmt.sh"}]}}' > "$f" ;;
      *) printf '%s' '{"theme":"dark","hooks":{"PostToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"log.sh"}]}]}}' > "$f" ;;
    esac
    run on --agent "$a" > /dev/null
    first=$(cat "$f")
    run on --agent "$a" > /dev/null
    eq "$(cat "$f")" "$first"
    run off --agent "$a" > /dev/null
    eq "$(mars_events "$f")" ""
    case "$a" in
      cursor) eq "$(perl -MJSON::PP -e 'local $/; print decode_json(<STDIN>)->{hooks}{afterFileEdit}[0]{command}' < "$f")" "./fmt.sh" ;;
      *) eq "$(perl -MJSON::PP -e 'local $/; my $d = decode_json(<STDIN>); print "$d->{theme} $d->{hooks}{PostToolUse}[0]{hooks}[0]{command}"' < "$f")" "dark log.sh" ;;
    esac
  done
}

test_other_agents_invalid_json() {
  for a in codex gemini cursor; do
    agent_home
    f=$(config_of "$a")
    mkdir -p "$(dirname "$f")"
    printf '{oops' > "$f"
    run on --agent "$a" > /dev/null 2>&1
    eq "$?" "1"
    eq "$(cat "$f")" "{oops"
  done
}

test_copilot_off_deletes_its_file() {
  agent_home
  run on --agent copilot > /dev/null
  run off --agent copilot > /dev/null
  [ -e "$(config_of copilot)" ] && fail "copilot hook file still present"
  return 0
}

test_copilot_hook_cannot_block() {
  agent_home
  run on --agent copilot > /dev/null
  cmd=$(perl -MJSON::PP -e 'local $/; print decode_json(<STDIN>)->{hooks}{preToolUse}[0]{bash}' < "$(config_of copilot)")
  case "$cmd" in *"|| true") ;; *) fail "pre hook can fail: $cmd" ;; esac
  broken=$(printf '%s' "$cmd" | sed 's/eta\.pl/missing.pl/')
  bash -c "$broken" < /dev/null > /dev/null 2>&1
  eq "$?" "0"
}

# ---------- Final review fixes ----------

claude_payload() {  # claude_payload EVENT TOOL ID SESSION [extra tool_input json]
  printf '{"session_id":"%s","hook_event_name":"%s","tool_name":"%s","tool_input":{"command":"npm test"%s},"tool_use_id":"%s"}' \
    "$4" "$1" "$2" "${5:-}" "$3"
}

test_failed_command_ends_running() {
  fresh
  claude_payload PreToolUse Bash t1 S | MARS_ETA_NOW=0 run start --agent claude
  claude_payload PostToolUseFailure Bash t1 S | MARS_ETA_NOW=7 run end --agent claude
  eq "$(file running)" ""
  eq "$(file history)" "npm test	7"
}

test_turn_end_clears_its_running() {
  fresh
  claude_payload UserPromptSubmit x x A | MARS_ETA_NOW=0 run turn-start
  claude_payload PreToolUse Bash t1 A | MARS_ETA_NOW=1 run start --agent claude
  claude_payload PreToolUse Bash t2 B | MARS_ETA_NOW=1 run start --agent claude
  claude_payload Stop x x A | MARS_ETA_NOW=9 run turn-end
  eq "$(cut -f5 "$MARS_ETA_DIR/running")" "B"
}

test_start_prunes_stale() {
  fresh
  printf 'old\tnpm test\tnpm test\t1\tS\n' > "$MARS_ETA_DIR/running"
  claude_payload PreToolUse Bash t1 S | MARS_ETA_NOW=$((7 * 3600)) run start --agent claude
  eq "$(cut -f1 "$MARS_ETA_DIR/running")" "t1"
}

test_background_command_not_timed() {
  fresh
  claude_payload PreToolUse Bash t1 S ',"run_in_background":true' | MARS_ETA_NOW=0 run start --agent claude
  eq "$(file running)" ""
}

test_powershell_tool_timed() {
  fresh
  claude_payload PreToolUse PowerShell t1 S | MARS_ETA_NOW=0 run start --agent claude
  claude_payload PostToolUse PowerShell t1 S | MARS_ETA_NOW=4 run end --agent claude
  eq "$(file history)" "npm test	4"
}

test_line_shows_own_session() {
  fresh
  printf 't1\tnpm test\tnpm test\t990\tA\nt2\tcargo build\tcargo build\t995\tB\n' > "$MARS_ETA_DIR/running"
  out=$(printf '{"session_id":"A"}' | MARS_ETA_NOW=1000 NO_COLOR=1 LANG=C.UTF-8 run line)
  case "$out" in *"npm test"*) ;; *) fail "session A sees: $out" ;; esac
  printf '\t100\t3\t160\n' > "$MARS_ETA_DIR/turn"
  printf 'A\t100\t5\t130\n' >> "$MARS_ETA_DIR/turn"
  rm "$MARS_ETA_DIR/running"
  out=$(printf '{"session_id":"A"}' | MARS_ETA_NOW=1000 NO_COLOR=1 LANG=C.UTF-8 run line --idle)
  eq "$out" "● mars  idle  last turn 30s, 5 steps"
}

test_config_with_comments_refused() {
  agent_home
  f=$(config_of gemini)
  mkdir -p "$(dirname "$f")"
  printf '{\n  // my theme\n  "theme": "dark"\n}\n' > "$f"
  local before; before=$(cat "$f")
  run on --agent gemini > /dev/null 2>&1
  eq "$?" "1"
  eq "$(cat "$f")" "$before"
}

test_backup_keeps_original() {
  claude_home
  printf '%s' '{"model":"opus"}' > "$SETTINGS"
  run on > /dev/null
  run off > /dev/null
  eq "$(cat "$MARS_ETA_DIR/backup/claude-settings.json")" '{"model":"opus"}'
}

test_hooks_use_absolute_perl() {
  claude_home
  run on > /dev/null
  cmd=$(json '$d->{hooks}{PreToolUse}[0]{hooks}[0]{command}')
  case "$cmd" in '"/'*|'"'[A-Za-z]:/*) ;; *) fail "perl is not an absolute path: $cmd" ;; esac
}

# ---------- runner ----------

for current in $(declare -F | awk '{print $3}' | grep '^test_'); do
  before=$failed
  "$current"
  [ "$failed" -eq "$before" ] && passed=$((passed + 1))
done

if [ "$failed" -gt 0 ]; then
  echo "eta tests: $failed failed, $passed passed"
  exit 1
fi
echo "eta tests: $passed passed"
