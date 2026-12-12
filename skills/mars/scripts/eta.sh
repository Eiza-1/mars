#!/usr/bin/env bash
# MARS ETA: a token-free progress line with estimates learned from your own past runs.
# Recording runs in eta.pl, which installed hooks call directly; these subcommands pass through
# to it for anyone calling eta.sh by hand. They print nothing and always exit 0.
#   eta.sh start|end --agent <a>    a tool call is about to run / finished
#   eta.sh turn-start|turn-end      the user sent a prompt / the agent finished (Claude Code)
#   eta.sh line [--idle]            print the progress line once; nothing when no turn is active unless --idle
#   eta.sh watch                    keep the line updating in this terminal (other agents)
# Agents: claude codex gemini copilot cursor. Data lives in $MARS_ETA_DIR (default ~/.mars/eta).

ETA_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ETA_PL="$ETA_HERE/eta.pl"

eta_key() { perl "$ETA_PL" key "$1"; }
eta_display() { perl "$ETA_PL" display "$@"; }

# Redraw the line in place once a second; Ctrl+C restores the cursor and ends cleanly.
eta_watch() {
  trap 'printf "\033[?25h\n"; exit 0' INT TERM
  printf '\033[?25l'
  while :; do
    printf '\r\033[K%s' "$(perl "$ETA_PL" line --idle < /dev/null)"
    sleep 1
  done
}

eta_agent_name() {
  case "$1" in
    claude) echo "Claude Code" ;;
    codex) echo "Codex" ;;
    gemini) echo "Gemini CLI" ;;
    copilot) echo "GitHub Copilot CLI" ;;
    cursor) echo "Cursor" ;;
  esac
}

eta_config_file() {
  case "$1" in
    claude) echo "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" ;;
    codex) echo "${CODEX_HOME:-$HOME/.codex}/hooks.json" ;;
    gemini) echo "$HOME/.gemini/settings.json" ;;
    copilot) echo "${COPILOT_HOME:-$HOME/.copilot}/hooks/mars-eta.json" ;;
    cursor) echo "$HOME/.cursor/hooks.json" ;;
    *) return 1 ;;
  esac
}

eta_unsupported() {
  echo "MARS ETA does not support '$1'. Use claude, codex, gemini, copilot, or cursor." >&2
}

# A path every shell an agent might use can run: C:/Users/... on Windows, unchanged elsewhere.
eta_portable_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi
}

eta_on() {
  local agent=$1 dir="${MARS_ETA_DIR:-$HOME/.mars/eta}" file pl perl_bin
  file=$(eta_config_file "$agent") || { eta_unsupported "$agent"; return 1; }
  command -v perl >/dev/null || { echo "MARS ETA needs perl, which Git for Windows and macOS include." >&2; return 1; }
  mkdir -p "$dir" || return 1
  # A fixed copy, so hooks keep working when a plugin update moves the skill folder.
  cp "$ETA_PL" "$dir/eta.pl" && cp "$ETA_HERE/eta.sh" "$dir/eta.sh" || return 1
  pl=$(eta_portable_path "$dir/eta.pl")
  perl_bin=$(eta_portable_path "$(command -v perl)")
  [ "$agent" = claude ] && export MARS_ETA_CLAUDE_VERSION="${MARS_ETA_CLAUDE_VERSION-$(claude --version 2>/dev/null < /dev/null)}"
  perl "$ETA_PL" merge "$agent" "$file" "$pl" "$perl_bin" || return 1
  echo "MARS ETA is on for $(eta_agent_name "$agent") ($file)."
  case "$agent" in
    claude)
      echo "Start a new session to see it in the status line. Say 'mars eta off' to remove it." ;;
    *)
      echo "Start a new session, then open a second terminal and run:"
      echo "  bash \"$(eta_portable_path "$dir/eta.sh")\" watch"
      [ "$agent" = codex ] && echo "Codex asks you to trust new hooks once: approve them with /hooks."
      [ "$agent" = cursor ] && echo "Cursor support is experimental: it follows Cursor's documented hook format but has not been tested in Cursor itself."
      echo "Say 'mars eta off' to remove it." ;;
  esac
}

eta_off() {
  local agent=$1 file
  file=$(eta_config_file "$agent") || { eta_unsupported "$agent"; return 1; }
  perl "$ETA_PL" unmerge "$agent" "$file" || return 1
  echo "MARS ETA is off for $(eta_agent_name "$agent"). Your timing history stays in ${MARS_ETA_DIR:-$HOME/.mars/eta}."
}

eta_main() {
  local agent=claude i
  for ((i = 2; i <= $#; i++)); do
    case "${!i}" in
      --agent) i=$((i + 1)); agent=${!i:-} ;;
      --agent=*) agent=${!i#*=} ;;
    esac
  done
  case "${1:-}" in
    on) eta_on "$agent"; exit $? ;;
    off) eta_off "$agent"; exit $? ;;
    start|end|turn-start|turn-end)
      perl "$ETA_PL" "$@" >/dev/null 2>&1
      exit 0 ;;
    line)
      perl "$ETA_PL" "$@"
      exit 0 ;;
    watch)
      eta_watch ;;
    *)
      echo "Usage: eta.sh on|off|line|watch|start|end|turn-start|turn-end [--agent claude|codex|gemini|copilot|cursor]" >&2
      exit 2 ;;
  esac
}

# Sourcing the file (tests) loads the functions without running anything.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then eta_main "$@"; fi
