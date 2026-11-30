# MARS

<img src="docs/banner.svg" alt="MARS wordmark beside a rust-colored planet" width="100%">

An Agent Skill that holds coding agents to small diffs and verified work, and keeps secrets, private files, and AI signatures out of your repo.

[Website and live demo](https://eiza-1.github.io/mars/) | [Read the rules](SKILL.md)

## Install

**Claude Code** on macOS, Linux, or Windows (Git Bash):

```bash
curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash
```

**Claude Code** on Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1 | iex
```

**Codex**: the same scripts with an agent option.

```bash
curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --agent codex
```

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Agent codex
```

**Other agents** (Cursor, GitHub Copilot, Gemini CLI, Antigravity, OpenCode, Pi, Hermes Agent, Replit, Windsurf, Kiro, Cline, Roo Code, Goose, Amp, and more) through the open-source [skills CLI](https://github.com/vercel-labs/skills), which needs Node.js:

```bash
npx skills add Eiza-1/mars -g -a <agent>     # for example -a cursor, -a github-copilot, -a gemini-cli
```

`-g` installs for your user account; leave it out to install into the current project only.

Start a new session afterwards. To read the scripts before running them: [install.sh](install.sh), [install.ps1](install.ps1).

## Use

Not sure where to start? Type `/mars` in Claude Code, or "mars help" in other agents, for a menu. Otherwise say what you need. Nothing is pushed, published, or rewritten unless you ask.

| You want | Say | In Claude Code | You get |
| --- | --- | --- | --- |
| **Build** | "plan this first" | `/mars plan` | A written plan before any edits |
|  | "fix this bug" | `/mars fix` | A failing test, the fix, and the passing output |
| **Check** | "check the repo for private stuff" | `/mars audit` | A report on every tracked file and commit message |
|  | "install the MARS hook" | `/mars hook` | Files and messages checked on every commit |
| **Ship** | "commit this" | `/mars commit` | A scanned commit in your style, under your name |
|  | "push it" | `/mars push` | A push, then a check of the pipeline and live site |
|  | "release it" | `/mars release` | A tag and release notes to approve first |
| **Rescue** | "undo the last commit" | `/mars undo` | A safe revert that keeps shared history |
|  | "I committed a secret" | `/mars leak` | Key rotation first, then history cleanup |
|  | "remove AI attribution" | `/mars credits` | AI co-author lines listed, then removed if you agree |
| **Present** | "polish this repo" | `/mars polish` | A clearer README, description, and topics |
|  | "make the repo private" | `/mars private` | A hosting warning before anything changes |

The scanner also runs on its own, from the root of any repo (path shown for Claude Code):

```console
$ bash ~/.claude/skills/mars/scripts/preflight.sh
MARS preflight: checking 3 staged files
  [private-path] .env
  [private-path] .impeccable/state.json
  [content] src/config.ts:1
MARS: review the items above. Keep private ones out (.gitignore + git rm --cached).
```

It exits 1 when anything is flagged. Suspected secrets are reported as `file:line` only. Add `--all` to check every tracked file, or `--history` to check past commit messages for AI attribution and secrets.

To check files and commit messages on every commit in a repo, whether you or an agent makes it, install the hooks from that repo:

```bash
bash ~/.claude/skills/mars/scripts/preflight.sh --install-hook
```

It leaves existing hooks or a `core.hooksPath` setup (such as Husky) alone and prints the lines to add instead. `git commit --no-verify` skips the checks once, and `--uninstall-hook` removes the hooks.

## How it works

```mermaid
flowchart TD
    A[Plan, edit, and test] --> B{preflight.sh}
    B -- flagged --> C[Unstage or ignore]
    C --> B
    B -- clean --> D[Commit and push when asked]
    D --> E[Check the live deploy]
```

| File | Purpose |
| --- | --- |
| [SKILL.md](SKILL.md) | The ten rule groups the agent follows |
| [scripts/preflight.sh](scripts/preflight.sh) | Flags private paths, secret patterns, machine paths, files over 5 MB, internal notes in READMEs, and AI attribution in commit messages |
| [scripts/image-gps.pl](scripts/image-gps.pl) | Finds JPEG, PNG, and WebP photos that contain GPS coordinates (needs perl, which Git for Windows includes) |
| [references/git-recovery.md](references/git-recovery.md) | Commands for purging files from history, removing attribution trailers, and restoring GitHub Pages |

## Update, check, uninstall

Scripts are for Claude Code and Codex. Pass an option after `bash -s --`, or after the PowerShell script block:

```bash
curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --check
```

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Check
```

| Action | Bash | PowerShell | Other agents |
| --- | --- | --- | --- |
| Check for updates | `--check` | `-Check` | |
| Update | `--update` | `-Update` | `npx skills update mars -g` |
| Uninstall | `--uninstall` | `-Uninstall` | `npx skills remove mars -g -a <agent>` |
| Target Codex | `--agent codex` | `-Agent codex` | |

| Agent | Install folder |
| --- | --- |
| Claude Code | `~/.claude/skills/mars`, or `$CLAUDE_CONFIG_DIR/skills/mars` if that variable is set |
| Codex | `~/.agents/skills/mars` |

## License

[MIT](LICENSE)
