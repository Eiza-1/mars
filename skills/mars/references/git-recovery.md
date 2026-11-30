# Git recovery and history cleanup

Read this before rewriting history, purging files, or fixing hosting after a visibility change. Every step here rewrites or removes; get the user's explicit go-ahead first.

## Before any rewrite

```bash
git status                     # must be clean
git fetch origin
git branch "backup-before-cleanup-$(date +%Y%m%d-%H%M%S)"
```

## Remove private files from all history

Untracking (`git rm --cached`) only hides a file from the latest commit; older commits still contain it. For a public repo, purge it. Prefer `git filter-repo` if installed:

```bash
git filter-repo --invert-paths --path <path1> --path <path2>
```

Without filter-repo:

```bash
FILTER_BRANCH_SQUELCH_WARNING=1 git filter-branch -f --index-filter \
  "git rm -r -q --cached --ignore-unmatch <path1> <path2>" -- main
```

## Replace a file's content in every commit

For example, a README that once held internal notes. Commit the clean version first, then:

```bash
BLOB=$(git hash-object -w README.md)
FILTER_BRANCH_SQUELCH_WARNING=1 git filter-branch -f --index-filter \
  "git ls-files --error-unmatch README.md >/dev/null 2>&1 && git update-index --cacheinfo 100644,$BLOB,README.md || true" -- main
```

## Remove AI attribution trailers from past commits

```bash
FILTER_BRANCH_SQUELCH_WARNING=1 git filter-branch -f --msg-filter \
  "sed '/^Co-Authored-By: Claude/d'" -- main
```

GitHub's Contributors sidebar is cached and updates later; `gh api repos/<owner>/<repo>/contributors` shows the current state immediately.

## Verify, then push

```bash
git log --oneline --all -- <path>     # must print nothing for purged paths
git diff backup-before-cleanup-<stamp> main --stat   # only the intended changes
git push --force-with-lease origin main
```

If the push is blocked by permissions, give the user the exact command to run. Tell them that commit IDs changed and that other clones need `git fetch && git reset --hard origin/main`.

## Purge old history locally

After `filter-branch`, `refs/original/` and the reflog keep the old commits alive on disk:

```bash
git update-ref -d refs/original/refs/heads/main
git reflog expire --expire=now --all
git gc --prune=now
```

Delete the backup branch once the user confirms everything is fine: `git branch -D backup-before-cleanup-<stamp>`.

If a real secret was ever pushed, rewriting history is not enough: forks, clones, and caches may already hold it. The user must rotate it at the provider.

## GitHub Pages down after a visibility change

On a free GitHub plan, Pages does not serve private repos. After making the repo public again, Pages may need re-enabling:

```bash
gh api -X POST repos/<owner>/<repo>/pages -f build_type=workflow
gh workflow run deploy.yml   # or push a commit
```

Alternatives that keep the repo private: GitHub Pro, Cloudflare Pages, or Netlify (both free and allow commercial use). Vercel Hobby is non-commercial only.
