#!/usr/bin/env bash
# Install, update, check, or remove the MARS skill for Claude Code.
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --check
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --update
#   curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --uninstall
# Works on macOS, Linux, and Windows (Git Bash). Needs curl and tar.

set -eu

REPO="Eiza-1/mars"
BRANCH="main"
DEST="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills/mars"
RAW="https://raw.githubusercontent.com/$REPO/$BRANCH"
TARBALL="https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH"
FILES="SKILL.md VERSION LICENSE scripts references"

die() { echo "MARS: $*" >&2; exit 1; }

installed_version() {
  if [ -f "$DEST/VERSION" ]; then tr -d ' \r\n' < "$DEST/VERSION"; else echo "none"; fi
}

latest_version() {
  curl -fsSL "$RAW/VERSION" | tr -d ' \r\n' || die "could not reach GitHub to read the latest version."
}

# A git checkout in the install folder is someone's working copy; replacing it would lose their work.
guard_checkout() {
  [ ! -e "$DEST/.git" ] || die "$DEST is a git checkout. Update it with 'git pull' instead."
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
  [ -f "$src/SKILL.md" ] || die "downloaded archive has no SKILL.md."

  # Build the new copy next to the old one so a failed copy never leaves a half-installed skill.
  staging="$DEST.new"
  rm -rf "$staging"
  mkdir -p "$staging"
  for f in $FILES; do
    [ -e "$src/$f" ] && cp -R "$src/$f" "$staging/"
  done
  chmod +x "$staging/scripts/"*.sh 2>/dev/null || true
  rm -rf "$DEST"
  mv "$staging" "$DEST"

  after=$(installed_version)
  if [ "$before" = "none" ]; then
    echo "MARS $after installed to $DEST"
  elif [ "$before" = "$after" ]; then
    echo "MARS $after reinstalled (already the latest) in $DEST"
  else
    echo "MARS updated from $before to $after in $DEST"
  fi
  echo "Start a new Claude Code session, then type /mars or just ask Claude to commit."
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
}

case "${1:-}" in
  ""|--install|--update) do_install ;;
  --check) do_check ;;
  --uninstall) do_uninstall ;;
  -h|--help) sed -n '2,8p' "$0" 2>/dev/null || echo "Options: --check, --update, --uninstall" ;;
  *) die "unknown option '$1'. Use --check, --update, or --uninstall." ;;
esac
