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
  eq "$(eta_display $'echo "a\tb"\necho c')" 'echo "a b" echo c'
  eq "$(eta_display 'npm run build:production -- --verbose --stats')" "npm run build:production"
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
  MARS_ETA_NOW=0 run turn-start < /dev/null
  MARS_ETA_NOW=5 run end --agent claude < "$FIX/claude-post.json"
  eq "$(file history)" ""
  eq "$(file turn)" "0	1	"
}

test_non_shell_tool_counts_step() {
  fresh
  MARS_ETA_NOW=0 run turn-start < /dev/null
  printf '%s' '{"hook_event_name":"PostToolUse","tool_name":"Read","tool_input":{"file_path":"/a"},"tool_use_id":"x"}' \
    | MARS_ETA_NOW=3 run end --agent claude
  eq "$(file turn)" "0	1	"
  eq "$(file history)" ""
}

test_turn_start_and_end() {
  fresh
  MARS_ETA_NOW=100 run turn-start < /dev/null
  eq "$(file turn)" "100	0	"
  MARS_ETA_NOW=110 run end --agent claude < "$FIX/claude-post.json"
  MARS_ETA_NOW=120 run end --agent claude < "$FIX/claude-post.json"
  MARS_ETA_NOW=300 run turn-end < /dev/null
  eq "$(file turn)" "100	2	300"
}

test_unwritable_dir_is_silent() {
  out=$(MARS_ETA_DIR=/nonexistent/mars-eta-test run start --agent claude < "$FIX/claude-pre.json" 2>&1)
  code=$?
  eq "$out" ""
  eq "$code" "0"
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
