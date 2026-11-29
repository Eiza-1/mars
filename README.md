# MARS

A skill for [Claude Code](https://docs.claude.com/en/docs/claude-code) that holds Claude to senior engineering habits on real projects: small, scoped diffs; no secrets or internal files in the repo; no AI attribution in your history; Conventional Commits that explain why; safe reverts; and builds and deploys checked before anything is called done.

Site: https://eiza-1.github.io/mars/

## Install

macOS, Linux, or Windows (Git Bash):

```bash
curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1 | iex
```

The skill is installed to `~/.claude/skills/mars` (or `$CLAUDE_CONFIG_DIR/skills/mars` if you set that variable). Start a new Claude Code session; MARS loads on its own when you write code, commit, push, or deploy, and you can call it directly with `/mars`.

## Check for updates, update, uninstall

| Action | macOS, Linux, Git Bash | PowerShell |
| --- | --- | --- |
| Check for updates | `curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh \| bash -s -- --check` | `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Check` |
| Update | `curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh \| bash -s -- --update` | `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Update` |
| Uninstall | `curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh \| bash -s -- --uninstall` | `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Uninstall` |

Read a script before piping it into a shell if you prefer: [install.sh](install.sh), [install.ps1](install.ps1).

## What is in the skill

- `SKILL.md`: the rules Claude follows, from planning and scope through code style, testing, secrets, attribution, git, and release.
- `scripts/preflight.sh`: a scanner Claude runs before committing. It flags private paths (`.env`, design-tool folders, briefs, keys), secret patterns, machine-specific paths, files over 5 MB, and internal notes in READMEs. Secret hits are reported as `file:line` only. Exit code 1 when anything is flagged, so it also works as a pre-commit hook.
- `references/git-recovery.md`: exact commands for purging files from history, removing attribution trailers, cleaning up after a rewrite, and restoring GitHub Pages.

## Licence

MIT
