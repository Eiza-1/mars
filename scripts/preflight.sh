#!/usr/bin/env bash
# MARS preflight: flag files that probably should not be in a client repo.
# Usage (from repo root):  preflight.sh          -> staged files
#                          preflight.sh --all    -> all tracked files
# Exit code 1 if anything is flagged, so it can also be used as a pre-commit hook.

set -u
if [ "${1:-}" = "--all" ]; then
  files=$(git ls-files); scope="tracked"; grep_scope=""
else
  files=$(git diff --cached --name-only --diff-filter=ACMR); scope="staged"; grep_scope="--cached"
fi
[ -z "$files" ] && { echo "MARS: no $scope files to check."; exit 0; }

flagged=0
report() { # $1 = label, $2 = lines
  [ -n "$2" ] || return 0
  echo "$2" | cut -c1-160 | sed "s|^|  [$1] |"
  flagged=1
}

echo "MARS preflight: checking $(echo "$files" | wc -l | tr -d ' ') $scope files"

# 1) Files that are private by name/location
path_re='(^|/)(\.env(\.[^/]*)?$|\.impeccable/|\.claude/|\.cursor/|\.aider|\.idea/|\.vscode/settings\.json|NOTES\.md$|TODO\.md$|PRODUCT\.md$|DESIGN\.md$|[^/]*brief[^/]*$|[^/]*invoice[^/]*$|[^/]*\.(pem|key|p12|pfx|sqlite3?|bak|zip|rar|7z|psd|ai)$|id_rsa|[^/]*credentials[^/]*\.json$|service-account[^/]*\.json$|node_modules/|dist/|__pycache__/|\.venv)'
report private-path "$(echo "$files" | grep -iE "$path_re" | grep -viE '\.env\.example$')"

# 2) Secrets, tokens and machine-specific paths inside text files
content_re='AKIA[0-9A-Z]{16}|sk-[A-Za-z0-9_-]{20,}|sk_live_[0-9A-Za-z]{20,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|hf_[A-Za-z0-9]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{35}|-----BEGIN [A-Z ]*PRIVATE KEY-----|[A-Za-z]:\\\\?Users\\\\?[A-Za-z]|/Users/[A-Za-z]+/|/home/[a-z]+/'
# Only file:line is printed so secret values never reach the terminal or a transcript.
report content "$(git grep $grep_scope -IinE "$content_re" -- . ':!package-lock.json' ':!yarn.lock' ':!pnpm-lock.yaml' 2>/dev/null | cut -d: -f1,2 | head -20)"
report content "$(git grep $grep_scope -IinE "(password|passwd|secret|api[_-]?key|access[_-]?token)[\"' ]*[:=][ ]*[\"'][^\"' ]{8,}" -- . ':!package-lock.json' 2>/dev/null | cut -d: -f1,2 | head -10)"

# 3) Large files (> 5 MB)
large=""
while IFS= read -r f; do
  [ -f "$f" ] || continue
  size=$(wc -c < "$f" | tr -d ' ')
  [ "$size" -gt 5242880 ] && large="$large$f ($((size/1048576)) MB)"$'\n'
done <<< "$files"
report large "$(printf '%s' "$large" | sed '/^$/d')"

# 4) Internal-sounding notes in READMEs (public-facing)
readmes=$(echo "$files" | grep -iE '(^|/)README(\.md)?$')
if [ -n "$readmes" ]; then
  report readme-internal "$(git grep $grep_scope -IinE "before launch|please confirm|client (wants|wanted|asked|request)|client's request|FIXME|do not share|confidential|invoice|pricing" -- $readmes 2>/dev/null | head -10)"
fi

if [ "$flagged" = 1 ]; then
  echo "MARS: review the items above. Keep private ones out (.gitignore + git rm --cached)."
  exit 1
fi
echo "MARS: nothing flagged."
