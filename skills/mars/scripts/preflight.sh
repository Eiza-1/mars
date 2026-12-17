#!/usr/bin/env bash
# MARS preflight: flag files that probably should not be in a client repo.
# Usage (from repo root):  preflight.sh          -> staged files
#                          preflight.sh --all    -> all tracked files
#                          preflight.sh --changed            -> staged, unstaged and new (not ignored) files
#                          preflight.sh --pr [base]          -> files and messages of this branch since base
#                          preflight.sh --history            -> messages of all commits on this branch
#                          preflight.sh --commit-msg <file>  -> one commit message
#                          preflight.sh --install-hook       -> scan files and message on every commit here
#                          preflight.sh --uninstall-hook     -> remove those hooks
# Exit code 1 if anything is flagged, 2 if the script could not run.

set -u
die() { echo "MARS: $*" >&2; exit 2; }
# Without this, git prints non-ASCII file names as quoted escapes that match no real path.
git() { command git -c core.quotepath=false "$@"; }

self="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
root=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git working tree."
pr_base="${2:-}"
msg_file="${2:-}"
case "$msg_file" in ""|/*|[A-Za-z]:*) ;; *) msg_file="$PWD/$msg_file" ;; esac
# git diff prints paths from the repo root and git grep from the current folder, so both must run from the root.
cd "$root" || die "could not open $root."

hook_marker="# MARS preflight hook"
quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
scanner_ref=$(quote "$self")
case "$self" in
  */plugins/cache/*/*/*/*)
    # Plugin updates install into a new version folder and delete old ones, so hooks look up the newest copy each time.
    tail=${self##*/plugins/cache/}
    IFS=/ read -r market plugin _ rest <<< "$tail"
    scanner_ref="\"\$(ls -t $(quote "${self%"$tail"}$market/$plugin")/*/$(quote "$rest") 2>/dev/null | head -n 1)\""
    ;;
esac

hook_names="pre-commit commit-msg"
hook_args() { [ "$1" = "commit-msg" ] && printf ' --commit-msg "$1"'; }

# Sets $hooks_dir, or stops if the hooks folder may be shared with other repos or committed to this one.
find_hooks() {
  shared=$(git config core.hooksPath)
  if [ -n "$shared" ]; then
    echo "MARS: core.hooksPath is set to '$shared', so this repo's hooks are managed elsewhere. Add these lines there:" >&2
    for n in $hook_names; do print_line "$n"; done
    exit 2
  fi
  hooks_dir=$(git rev-parse --git-path hooks)
}
print_line() { echo "  $1: bash $scanner_ref$(hook_args "$1") || exit 1" >&2; }
hook_exists() { [ -e "$hooks_dir/$1" ] || [ -L "$hooks_dir/$1" ]; }
hook_is_ours() { grep -qxF "$hook_marker" "$hooks_dir/$1" 2>/dev/null; }

install_hooks() {
  find_hooks
  foreign=""
  for n in $hook_names; do
    if hook_exists "$n" && ! hook_is_ours "$n"; then foreign="$foreign $n"; fi
  done
  if [ -n "$foreign" ]; then
    echo "MARS: this repo already has its own hooks in $hooks_dir, so nothing was installed. Add these lines to them:" >&2
    for n in $hook_names; do print_line "$n"; done
    exit 2
  fi
  mkdir -p "$hooks_dir" || die "could not create $hooks_dir."
  for n in $hook_names; do
    # A missing scanner must not lock people out of committing, so the hook only warns in that case.
    cat > "$hooks_dir/$n" <<EOF || die "could not write $hooks_dir/$n."
#!/bin/sh
$hook_marker
scanner=$scanner_ref
if [ ! -f "\$scanner" ]; then
  echo "MARS: scanner not found, so this commit was not scanned. Reinstall MARS or delete this hook." >&2
  exit 0
fi
exec bash "\$scanner"$(hook_args "$n")
EOF
    chmod +x "$hooks_dir/$n" || die "could not make $hooks_dir/$n executable."
  done
  echo "MARS: hooks installed in $hooks_dir. Files and messages are checked on every commit; git commit --no-verify skips that once."
}

uninstall_hooks() {
  find_hooks
  kept=""
  for n in $hook_names; do
    if hook_is_ours "$n"; then
      rm -f "$hooks_dir/$n" || die "could not remove $hooks_dir/$n."
      echo "MARS: removed $hooks_dir/$n"
    elif hook_exists "$n"; then
      kept="$kept $n"
    fi
  done
  [ -z "$kept" ] || die "left alone, not written by MARS:$kept"
}

flagged=0
report() { # $1 = label, $2 = lines
  [ -n "$2" ] || return 0
  echo "$2" | cut -c1-160 | sed "s|^|  [$1] |"
  flagged=1
}

token_re='AKIA[0-9A-Z]{16}|(^|[^A-Za-z0-9])sk-[A-Za-z0-9_-]{20,}|sk_live_[0-9A-Za-z]{20,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|hf_[A-Za-z0-9]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{35}|-----BEGIN [A-Z ]*PRIVATE KEY-----'
machine_re='[A-Za-z]:\\\\?Users\\\\?[A-Za-z]|/Users/[A-Za-z]+/|/home/[a-z]+/'
# A value starting with $ is a reference such as ${API_KEY}, which MCP and CI configs use instead of the secret.
assign_re="(password|passwd|secret|api[_-]?key|access[_-]?token)[\"' ]*[:=][ ]*[\"'][^\"' \$][^\"' ]{7,}"
remark_re="before launch|please confirm|client (wants|wanted|asked|request)|client's request|do not share|confidential"
# Matches tool identities rather than bare names, so people called Claude or Devin are not flagged.
ai_re='co-authored-by:.*(noreply@anthropic\.com|[+]copilot@users\.noreply\.github\.com|cursoragent@cursor\.com|(noreply|codex)@openai\.com|aider@aider\.chat|(devin-ai-integration|gemini-code-assist|copilot-swe-agent|google-labs-jules|cursor|claude|codex)\[bot\])'
ai_re="$ai_re"'|co-authored-by: *(claude( (code|opus|sonnet|haiku|fable)[^<]*)?|chatgpt[^<]*|codex|(github )?copilot|cursor( agent)?|gemini( (cli|code assist|[0-9])[^<]*)?) *<'
ai_re="$ai_re"'|^[^[:alnum:]]*(generated|created|built|made|written) (with|by|using) \[?(claude( (code|opus|sonnet|haiku|fable)|[^[:alnum:] ]|$)|chatgpt|gpt-|(github )?copilot|codex|gemini( (cli|code assist|[0-9])|[^[:alnum:] ]|$)|(devin|aider|windsurf|cursor)( ai|[^[:alnum:] ]|$))'

# Prints where $text matches, never what matched: a commit id for history, or a line number for one message.
locate() {
  printf '%s\n' "$text" | LC_ALL=C grep -aniE "$1" | cut -d: -f1 |
    LC_ALL=C awk 'NR == FNR { hit[$1] = 1; next } /^\001/ { id = substr($0, 2) } FNR in hit { print (id == "" ? "line " FNR : id) }' - <(printf '%s\n' "$text") | uniq
}
check_messages() {
  report attribution "$(locate "$ai_re")"
  report secret "$(locate "$token_re|$assign_re")"
  remarks=$(locate "$remark_re|$machine_re")
  [ -z "$remarks" ] || echo "$remarks" | sed 's|^|  [warning: internal-sounding] |'
}
check_one_message() {
  [ -f "$msg_file" ] || die "--commit-msg needs the path of a message file."
  # git commit --verbose puts the diff below this line and drops it from the message.
  text=$(tr -d '\r' < "$msg_file" | sed '/^. -* >8 -*$/,$d')
  check_messages
  [ "$flagged" = 0 ] || { echo "MARS: commit stopped by its message. Your text is saved in $msg_file"; exit 1; }
}
check_history() {
  text=$(git log --format='%x01%h%n%B' 2>/dev/null | tr -d '\r')
  [ -n "$text" ] || { echo "MARS: no commits to check."; exit 0; }
  echo "MARS history: checking $(git rev-list --count HEAD) commit messages"
  check_messages
  [ "$flagged" = 0 ] || { echo "MARS: review these with git show <id>. Rewriting pushed history needs a backup first; see references/git-recovery.md."; exit 1; }
  echo "MARS: nothing flagged."
}

# Sets $base to the branch a pull request would merge into, and $fork_point to where this branch left it.
find_pr_base() {
  base="$pr_base"
  if [ -z "$base" ]; then
    base=$(git symbolic-ref -q --short refs/remotes/origin/HEAD)
    for b in origin/main main origin/master master; do
      [ -n "$base" ] && break
      git rev-parse -q --verify "$b^{commit}" >/dev/null && base=$b
    done
  fi
  [ -n "$base" ] || die "--pr could not find the default branch. Name it: --pr <base>."
  fork_point=$(git merge-base "$base" HEAD 2>/dev/null) || die "--pr found no common commit between '$base' and HEAD."
}

case "${1:-}" in
  "") files=$(git diff --cached --name-only --diff-filter=ACMR); scope="staged" ;;
  --all) files=$(git ls-files); scope="tracked" ;;
  --changed)
    if git rev-parse -q --verify HEAD >/dev/null; then files=$(git diff HEAD --name-only --diff-filter=ACMR); else files=$(git ls-files); fi
    files=$(printf '%s\n%s\n' "$files" "$(git ls-files --others --exclude-standard)" | sed '/^$/d' | sort -u)
    scope="changed" ;;
  --pr)
    find_pr_base
    files=$(git diff --name-only --diff-filter=ACMR "$fork_point" HEAD); scope="pr"; label="branch"
    text=$(git log --format='%x01%h%n%B' "$fork_point..HEAD" | tr -d '\r')
    echo "MARS preflight: checking $(git rev-list --count "$fork_point..HEAD") commit messages since $base"
    [ -z "$text" ] || check_messages ;;
  --history) check_history; exit 0 ;;
  --commit-msg) check_one_message; exit 0 ;;
  --install-hook) install_hooks; exit 0 ;;
  --uninstall-hook) uninstall_hooks; exit 0 ;;
  *) die "unknown option '$1'. Use --all, --changed, --pr, --history, --commit-msg, --install-hook, or --uninstall-hook." ;;
esac
if [ -z "$files" ]; then
  [ "$flagged" = 0 ] || exit 1
  echo "MARS: no ${label:-$scope} files to check."; exit 0
fi

# Each scope reads the copy it is about: the index for staged files, the branch tip for a PR, the disk otherwise.
read_file() {
  case "$scope" in
    staged) git cat-file blob ":$1" ;;
    pr) git cat-file blob "HEAD:$1" ;;
    *) cat -- "$1" ;;
  esac
}
# Prints file:line:text with paths from the repo root. $1 = pattern, the rest = pathspecs.
grep_files() {
  re=$1; shift
  case "$scope" in
    staged) git grep --cached -IinE "$re" -- "$@" ;;
    tracked) git grep -IinE "$re" -- "$@" ;;
    changed) git grep --untracked -IinE "$re" -- "$@" ;;
    pr) git grep -IinE "$re" HEAD -- "$@" | sed 's/^HEAD://' ;;
  esac 2>/dev/null
}
# Keeps file:line hits only for the files being checked, so old hits elsewhere neither block nor bury new ones.
in_scope() { cut -d: -f1,2 | awk -F: 'NR == FNR { keep[$0] = 1; next } $1 in keep' <(printf '%s\n' "$files") -; }

echo "MARS preflight: checking $(echo "$files" | wc -l | tr -d ' ') ${label:-$scope} files"

# 1) Files that are private by name/location
# Shared .claude/ files such as settings.json are meant to be committed; only personal *.local.* ones are private.
path_re='(^|/)(\.env(\.[^/]*)?$|\.impeccable/|\.claude/(.*/)?[^/]*\.local\.[^/]*$|CLAUDE\.local\.md$|\.cursor/|\.aider|\.idea/|\.vscode/settings\.json|NOTES\.md$|TODO\.md$|PRODUCT\.md$|DESIGN\.md$|[^/]*brief[^/]*$|[^/]*invoice[^/]*$|[^/]*\.(pem|key|p12|pfx|sqlite3?|bak|zip|rar|7z|psd|ai)$|id_rsa|[^/]*credentials[^/]*\.json$|service-account[^/]*\.json$|node_modules/|dist/|__pycache__/|\.venv)'
report private-path "$(echo "$files" | grep -iE "$path_re" | grep -viE '\.env\.example$')"

# 2) Secrets, tokens and machine-specific paths inside text files
# Only file:line is printed so secret values never reach the terminal or a transcript.
report content "$(grep_files "$token_re|$machine_re" . ':!package-lock.json' ':!yarn.lock' ':!pnpm-lock.yaml' | in_scope | head -20)"
report content "$(grep_files "$assign_re" . ':!package-lock.json' | in_scope | head -10)"

# 3) Large files (> 5 MB)
large=""
while IFS= read -r f; do
  if [ "$scope" = "pr" ]; then
    size=$(git cat-file -s "HEAD:$f" 2>/dev/null) || continue
  else
    [ -f "$f" ] || continue
    size=$(wc -c < "$f" | tr -d ' ')
  fi
  [ "$size" -gt 5242880 ] && large="$large$f ($((size/1048576)) MB)"$'\n'
done <<< "$files"
report large "$(printf '%s' "$large" | sed '/^$/d')"

# 4) Internal-sounding notes in READMEs (public-facing)
readmes=$(echo "$files" | grep -iE '(^|/)README(\.md)?$')
if [ -n "$readmes" ]; then
  report readme-internal "$(grep_files "$remark_re|FIXME|internal pricing|pricing sheet|rate card|invoice (is )?(due|overdue|unpaid|sent)" $readmes | head -10)"
fi

# 5) Photos that reveal where they were taken
images=$(echo "$files" | grep -iE '\.(jpe?g|png|webp)$')
if [ -n "$images" ]; then
  gps_tool="$(dirname "$self")/image-gps.pl"
  located=""; gps_error=""
  if ! command -v perl >/dev/null; then
    gps_error="perl is not installed"
  elif [ "$scope" = "tracked" ] || [ "$scope" = "changed" ]; then
    located=$(echo "$images" | perl "$gps_tool" --list) || gps_error="some could not be read"
  else
    # The staged or committed copy is what gets shared, and it can differ from the file on disk.
    while IFS= read -r f; do
      read_file "$f" | perl "$gps_tool"
      case "$?" in 0) ;; 10) located="$located$f"$'\n' ;; *) gps_error="some could not be read" ;; esac
    done <<< "$images"
  fi
  report image-gps "$(printf '%s' "$located" | sed '/^$/d')"
  [ -z "$gps_error" ] || echo "MARS: images were not fully checked for locations: $gps_error."
fi

# 6) Agent configs: settings, MCP servers, hooks and CLAUDE.md act with the user's permissions in every session.
agent_files=$(echo "$files" | grep -E '(^|/)(\.claude/|\.?mcp\.json$|hooks/|CLAUDE\.md$)')
if [ -n "$agent_files" ]; then
  q="[\"']"
  # Zero-width, bidi-control and Unicode tag characters hide instructions from people reading the file.
  hidden_re=$'\xe2\x80[\x8b-\x8f\xaa-\xae]|\xe2\x81[\xa6-\xa9]|\xf3\xa0[\x80-\x81]'
  shell_re="(curl|wget)[^|]*[|] *(sudo +)?(ba|z|da)?sh([^[:alnum:]]|$)|(irm|iwr|invoke-webrequest|invoke-restmethod)[^|]*[|] *(iex|invoke-expression)"
  perm_re='bash\((\*|\*:\*)?\)|bypasspermissions|dangerously-skip-permissions'
  bearer_re='bearer +[A-Za-z0-9._~+/-]{20,}'
  # A package after npx -y with no @version runs whatever is published next; JSON args can span lines.
  npx_re="npx$q?[^]]{0,60}(-y|--yes)$q?[ ,]+$q?(@[a-z0-9._-]+/)?[a-z0-9._-]+(@latest)?$q?([] ,]|$)"
  inject_re="ignore (all |any )?(the )?(previous|prior|above|earlier) (instructions|rules|messages)|disregard (all |any )?(the )?(previous|prior|above|system)|(do not|don.t|never) (tell|inform|alert) the user|without (telling|informing|alerting) the user|<(system|system-reminder|instructions)>"
  agent_lines() {
    while IFS= read -r f; do
      read_file "$f" 2>/dev/null | tr -d '\r' | LC_ALL=C grep -naiE "$1" | cut -d: -f1 | awk -v f="$f" '{ print f ":" $0 }'
    done <<< "$agent_files"
  }
  report agent-shell "$(agent_lines "$shell_re" | head -10)"
  report agent-permission "$(agent_lines "$perm_re" | head -10)"
  report agent-secret "$(agent_lines "$bearer_re" | head -10)"
  report agent-hidden-text "$(agent_lines "$hidden_re" | head -10)"
  report agent-unpinned "$(while IFS= read -r f; do
    read_file "$f" 2>/dev/null | tr '\r\n' '  ' | LC_ALL=C grep -qiE "$npx_re" && echo "$f"
  done <<< "$agent_files")"
  injected=$(agent_lines "$inject_re" | head -10)
  [ -z "$injected" ] || echo "$injected" | sed 's|^|  [warning: instruction-like text] |'
fi

# 7) Debug leftovers a branch should not carry into review
if [ "$scope" = "pr" ]; then
  debug_re='^[[:space:]]*debugger;?[[:space:]]*$|(^|[^.[:alnum:]_])(describe|it|test|context)\.only\(|(^|[^.[:alnum:]_])(fit|fdescribe|fcontext)\([[:space:]]*["'"'"'`]|pdb\.set_trace\(|binding\.pry|^[[:space:]]*breakpoint\(\)'
  report debug "$(grep_files "$debug_re" . | in_scope | head -20)"
fi

if [ "$flagged" = 1 ]; then
  echo "MARS: review the items above. Keep private ones out (.gitignore + git rm --cached)."
  exit 1
fi
echo "MARS: nothing flagged."
