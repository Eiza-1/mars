#!/usr/bin/env bash
# MARS ETA: a token-free progress line with estimates learned from your own past runs.
# Recording runs in eta.pl, which installed hooks call directly; these subcommands pass through
# to it for anyone calling eta.sh by hand. They print nothing and always exit 0.
#   eta.sh start|end --agent <a>    a shell command is about to run / a tool call finished
#   eta.sh turn-start|turn-end      the user sent a prompt / the agent finished (Claude Code)
#   eta.sh line                     print the progress line once (Claude Code status line)
#   eta.sh watch                    keep the line updating in this terminal (other agents)
# Agents: claude codex gemini copilot cursor. Data lives in $MARS_ETA_DIR (default ~/.mars/eta).

ETA_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ETA_PL="$ETA_HERE/eta.pl"

eta_key() { perl "$ETA_PL" key "$1"; }
eta_display() { perl "$ETA_PL" display "$1"; }

# Redraw the line in place once a second; Ctrl+C restores the cursor and ends cleanly.
eta_watch() {
  trap 'printf "\033[?25h\n"; exit 0' INT TERM
  printf '\033[?25l'
  while :; do
    printf '\r\033[K%s' "$(perl "$ETA_PL" line)"
    sleep 1
  done
}

eta_main() {
  case "${1:-}" in
    start|end|turn-start|turn-end)
      perl "$ETA_PL" "$@" >/dev/null 2>&1
      exit 0 ;;
    line)
      perl "$ETA_PL" line
      exit 0 ;;
    watch)
      eta_watch ;;
    *)
      echo "Usage: eta.sh line|watch|start|end|turn-start|turn-end [--agent claude|codex|gemini|copilot|cursor]" >&2
      exit 2 ;;
  esac
}

# Sourcing the file (tests) loads the functions without running anything.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then eta_main "$@"; fi
