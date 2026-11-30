# MARS

An Agent Skill for Claude Code, Codex, and other coding agents that holds them to senior engineering habits on real projects: small, scoped diffs; no secrets or internal files in the repo; no AI attribution in your history; commit messages that match your history and explain why; safe reverts; and builds and deploys checked before anything is called done.

Site: https://eiza-1.github.io/mars/

## Install

MARS is a standard Agent Skill (a folder with a `SKILL.md`), so any skills-aware coding agent can load it.

### Claude Code

macOS, Linux, or Windows (Git Bash):

```bash
curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash
```

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1 | iex
```

Installs to `~/.claude/skills/mars` (or `$CLAUDE_CONFIG_DIR/skills/mars` if you set that variable).

### Codex

```bash
curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --agent codex
```

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Agent codex
```

Installs to `~/.agents/skills/mars`, the folder Codex loads personal skills from.

### Other agents

GitHub Copilot, Cursor, Gemini CLI, Antigravity, OpenCode, Pi, Hermes Agent, Replit, Windsurf, Kiro, Cline, Roo Code, Goose, Amp, and more, through the open-source [skills CLI](https://github.com/vercel-labs/skills) (needs Node.js):

```bash
npx skills add Eiza-1/mars -g -a <agent>     # for example -a cursor, -a github-copilot, -a gemini-cli
```

`-g` installs for your user account; leave it out to install into the current project only.

Start a new session afterwards; the agent loads MARS when you write code, commit, push, or deploy.

## Check for updates, update, uninstall

Claude Code (add `--agent codex` or `-Agent codex` for Codex):

| Action | macOS, Linux, Git Bash | PowerShell |
| --- | --- | --- |
| Check for updates | `curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh \| bash -s -- --check` | `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Check` |
| Update | `curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh \| bash -s -- --update` | `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Update` |
| Uninstall | `curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh \| bash -s -- --uninstall` | `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Uninstall` |

Other agents: `npx skills ls -g` lists what is installed, `npx skills update mars -g` updates, `npx skills remove mars -g -a <agent>` uninstalls.

Read a script before piping it into a shell if you prefer: [install.sh](install.sh), [install.ps1](install.ps1).

## What is in the skill

- `SKILL.md`: the rules the agent follows, from planning and scope through code style, testing, secrets, attribution, git, and release to how the repository is presented.
- `scripts/preflight.sh`: a scanner the agent runs before committing. It flags private paths (`.env`, design-tool folders, briefs, keys), secret patterns, machine-specific paths, files over 5 MB, and internal notes in READMEs. Secret hits are reported as `file:line` only. Exit code 1 when anything is flagged, so it also works as a pre-commit hook.
- `references/git-recovery.md`: exact commands for purging files from history, removing attribution trailers, cleaning up after a rewrite, and restoring GitHub Pages.

## Licence

MIT
