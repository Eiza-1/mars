#!/usr/bin/env bash
# Install, update, check, or remove the MARS skills (mars and mars-setup) for Claude Code or Codex.
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --check
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --update
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --uninstall
# Add "--agent codex" to any of these to target Codex (~/.agents/skills) instead of Claude Code.
# Works on macOS, Linux, and Windows (Git Bash). Needs curl and tar.

set -eu

REPO="Eiza-1/mars"
BRANCH="main"
RAW="https://raw.githubusercontent.com/$REPO/$BRANCH"
TARBALL="https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH"
SKILL="skills/mars"
SETUP_SKILL="skills/mars-setup"

die() { echo "MARS: $*" >&2; exit 1; }

installed_version() {
  if [ -f "$DEST/VERSION" ]; then tr -d ' \r\n' < "$DEST/VERSION"; else echo "none"; fi
}

latest_version() {
  curl -fsSL "$RAW/VERSION" | tr -d ' \r\n' || die "could not reach GitHub to read the latest version."
}

# A git checkout in the install folder is someone's working copy; replacing it would lose their work.
guard_checkout() {
  for d in "$DEST" "$SETUP_DEST"; do
    [ ! -e "$d/.git" ] || die "$d is a git checkout. Update it with 'git pull' instead."
  done
}

# Build the new copy next to the old one so a failed copy never leaves a half-installed skill.
place() {
  staging="$2.new"
  rm -rf "$staging"
  mkdir -p "$staging"
  cp -R "$1/." "$staging/"
  cp "$src/VERSION" "$src/LICENSE" "$staging/"
  rm -rf "$2"
  mv "$staging" "$2"
}

do_install() {
  command -v curl >/dev/null || die "curl is required."
  command -v tar >/dev/null || die "tar is required."
  guard_checkout
  before=$(installed_version)

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL "$TARBALL" | tar -xz -C "$tmp" || die "download failed."
  src="$tmp/mars-$BRANCH"
  [ -f "$src/$SKILL/SKILL.md" ] || die "downloaded archive has no SKILL.md."

  place "$src/$SKILL" "$DEST"
  chmod +x "$DEST/scripts/"*.sh 2>/dev/null || true
  if [ -f "$src/$SETUP_SKILL/SKILL.md" ]; then
    place "$src/$SETUP_SKILL" "$SETUP_DEST"
    echo "mars-setup installed to $SETUP_DEST"
  fi

  after=$(installed_version)
  if [ "$before" = "none" ]; then
    echo "MARS $after installed to $DEST"
  elif [ "$before" = "$after" ]; then
    echo "MARS $after reinstalled (already the latest) in $DEST"
  else
    echo "MARS updated from $before to $after in $DEST"
  fi
  echo "Start a new $AGENT_NAME session, then ask it to commit or call the mars skill by name."
}

do_check() {
  current=$(installed_version)
  latest=$(latest_version)
  if [ "$current" = "none" ]; then
    echo "MARS is not installed. Latest version: $latest"
  elif [ "$current" = "$latest" ]; then
    echo "MARS $current is up to date."
  else
    echo "MARS $current is installed; $latest is available. Run the installer with --update."
  fi
}

do_uninstall() {
  if [ ! -d "$DEST" ]; then
    echo "MARS is not installed in $DEST"
    return
  fi
  guard_checkout
  [ -f "$DEST/SKILL.md" ] || die "$DEST does not look like the MARS skill; leaving it alone."
  rm -rf "$DEST"
  echo "MARS removed from $DEST"
  if grep -q '^name: mars-setup' "$SETUP_DEST/SKILL.md" 2>/dev/null; then
    rm -rf "$SETUP_DEST"
    echo "mars-setup removed from $SETUP_DEST"
  fi
}

action="install"
agent="claude"
while [ $# -gt 0 ]; do
  case "$1" in
    --install|--update) action="install" ;;
    --check) action="check" ;;
    --uninstall) action="uninstall" ;;
    --agent) [ $# -ge 2 ] || die "--agent needs a value: claude or codex"; agent="$2"; shift ;;
    --agent=*) agent="${1#*=}" ;;
    -h|--help) action="help" ;;
    *) die "unknown option '$1'. Use --check, --update, --uninstall, or --agent codex." ;;
  esac
  shift
done

case "$agent" in
  claude|claude-code) DEST="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills/mars"; AGENT_NAME="Claude Code" ;;
  codex) DEST="$HOME/.agents/skills/mars"; AGENT_NAME="Codex" ;;
  *) die "unknown agent '$agent'. Use claude or codex; for other agents run: npx skills add Eiza-1/mars -g" ;;
esac
SETUP_DEST="$(dirname "$DEST")/mars-setup"

case "$action" in
  install) do_install ;;
  check) do_check ;;
  uninstall) do_uninstall ;;
  help) echo "Options: --check, --update, --uninstall, --agent claude|codex" ;;
esac
