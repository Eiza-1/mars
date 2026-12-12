# MARS Conduct

One skill that holds Claude to senior engineering habits on real projects: small, scoped diffs; secrets and private files kept out of the repo; commits under your name with no AI attribution; safe reverts; and builds and deploys checked before anything is called done.

## Use

Type `/mars` for a menu, or say what you need:

| Say | You get |
| --- | --- |
| "plan this first" | A written plan before any edits |
| "fix this bug" | A failing test, the fix, and the passing output |
| "check the repo for private stuff" | A report on tracked files and commit messages |
| "ship it" | Checks, commit, push, and deploy check in one go |
| "commit this" | A checked commit in your style, under your name |
| "push it" | Your finished work pushed, then a check of the pipeline and live site |
| "release it" | A version and release notes to approve once, then published |
| "undo the last commit" | A safe revert that keeps shared history |
| "I committed a secret" | Key rotation first, then history cleanup |
| "remove AI attribution" | AI co-author lines listed, then removed if you agree |
| "polish this repo" | A clearer README, description, and topics |
| "make the repo private" | A hosting warning before anything changes |

Nothing is pushed, published, or rewritten unless you ask.

## What it contains

Text only: one skill and one reference page on recovering git history. It has no scripts, hooks, or servers, and sends nothing anywhere. Its checks are ordinary git commands that Claude runs in your repo.

MARS Conduct is the text-only edition of MARS. The [MARS website](https://eiza-1.github.io/mars/) covers the full version, which adds a scanner and commit hooks.

## Privacy

[Privacy](https://eiza-1.github.io/mars/privacy.html): no server, account, or tracking, and the author receives no data.

## License

MIT
