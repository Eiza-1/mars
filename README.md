<p align="center">
  <img src="docs/banner.svg" alt="MARS wordmark beside a rust-colored planet" width="100%">
</p>

<h3 align="center">Your coding agent's work, ready for a client to read.</h3>
<p align="center">Small diffs, verified changes, and no secrets, private files, or AI signatures in your repo.</p>

<p align="center">
  <a href="#install"><b>Install</b></a> · <a href="#use">Use</a> · <a href="#how-it-works">How it works</a> · <a href="https://eiza-1.github.io/mars/">Website</a> · <a href="#help">Help</a>
</p>

<p align="center">
  <a href="https://github.com/Eiza-1/mars/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Eiza-1/mars?color=B5532A"></a>
  <a href="https://github.com/Eiza-1/mars/actions/workflows/check.yml"><img alt="Checks" src="https://github.com/Eiza-1/mars/actions/workflows/check.yml/badge.svg?branch=main"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/github/license/Eiza-1/mars?color=555"></a>
</p>

**Free, open source, and nothing leaves your machine.** MARS is an Agent Skill for Claude Code, Codex, Cursor, and other coding agents. It is for developers whose repos are read by other people, such as clients, reviewers, or open-source users, and who want an agent's work to read like their own. This repository holds the rules, the scanner, the installers, and the website.

<p align="center">
  <img src="docs/demo.svg" alt="Terminal session: MARS installs its commit hook, stops a commit that includes .env and design-tool state, then stops a commit message with an AI co-author line, and lets the clean commit through" width="100%">
</p>
<p align="center"><sub>A real run: MARS stops a key, tool state, and an AI co-author line before they reach the repo.</sub></p>

- **Plans first** for non-trivial edits, then changes only the lines the task needs
- **Catches leaks before they ship:** staged files, whole branches before a pull request, and agent configs such as MCP servers, hooks, and permissions; secret values are never printed
- **Commits under your name** in your repo's style, with no AI co-author lines
- **Undoes safely:** `git revert` on shared branches, and a backup branch before any history rewrite
- **Checks the result** after a push: the pipeline and the live URL
- **Shows real timings** for long commands in your status bar, with no tokens used

**Works with** Claude Code · Codex · Cursor · GitHub Copilot · Gemini CLI · Windsurf · and other agents that read skills.

## Install

In Claude Code, type:

```text
/plugin marketplace add Eiza-1/mars
/plugin install mars@mars
```

Start a new session, then type `/mars` for the menu. Install MARS once per agent; two installs load its rules twice.

Coming soon: MARS in Anthropic's official plugin directory.

<details>
<summary>Other ways to install: script, Codex, Cursor, Copilot, Gemini CLI, and more</summary>

**Claude Code without the plugin system** on macOS, Linux, or Windows (Git Bash):

```bash
curl -fsSL https://eiza-1.github.io/mars/install.sh | bash
```

**Claude Code without the plugin system** on Windows (PowerShell):

```powershell
irm https://eiza-1.github.io/mars/install.ps1 | iex
```

**Codex**: the same with `codex` in place of `install`.

```bash
curl -fsSL https://eiza-1.github.io/mars/codex.sh | bash
```

```powershell
irm https://eiza-1.github.io/mars/codex.ps1 | iex
```

**Other agents** (Cursor, GitHub Copilot, Gemini CLI, Antigravity, OpenCode, Pi, Hermes Agent, Replit, Windsurf, Kiro, Cline, Roo Code, Goose, Amp, and more) through the open-source [skills CLI](https://github.com/vercel-labs/skills), which needs Node.js:

```bash
npx skills add Eiza-1/mars -g -a <agent>     # for example -a cursor, -a github-copilot, -a gemini-cli
```

`-g` installs for your user account; leave it out to install into the current project only.

Start a new session afterwards. The short links only fetch [install.sh](install.sh) and [install.ps1](install.ps1), which you can read first.

</details>

## Use

Not sure where to start? Type `/mars` in Claude Code, or "mars help" in other agents, for a menu. Otherwise say what you need. Nothing is pushed, published, or rewritten unless you ask.

| You want | Say | In Claude Code | You get |
| --- | --- | --- | --- |
| **Build** | "plan this first" | `/mars plan` | A written plan before any edits |
|  | "fix this bug" | `/mars fix` | A failing test, the fix, and the passing output |
| **Check** | "check the repo for private stuff" | `/mars audit` | A report on every tracked file and commit message |
|  | "install the MARS hook" | `/mars hook` | Files and messages checked on every commit |
| **Ship** | "ship it" | `/mars ship` | Scan, commit, push, and deploy check in one go |
|  | "commit this" | `/mars commit` | A scanned commit in your style, under your name |
|  | "push it" | `/mars push` | Your finished work pushed, then a check of the pipeline and live site |
|  | "release it" | `/mars release` | A version and release notes to approve once, then published |
| **Rescue** | "undo the last commit" | `/mars undo` | A safe revert that keeps shared history |
|  | "I committed a secret" | `/mars leak` | Key rotation first, then history cleanup |
|  | "remove AI attribution" | `/mars credits` | AI co-author lines listed, then removed if you agree |
|  | "check this branch before the PR" | Ask the agent | Changed files and messages checked, plus debug leftovers |
| **Present** | "polish this repo" | `/mars polish` | A README that shows the product on the first screen, plus community files and About fields |
|  | "make the repo private" | `/mars private` | A hosting warning before anything changes |
| **Watch** | "show progress and ETA" | `/mars eta` | A live line with real timings, no tokens used |

The scanner also runs on its own, from the root of any repo. The path shown is for the script install; with the plugin, ask the agent to run it.

```console
$ bash ~/.claude/skills/mars/scripts/preflight.sh
MARS preflight: checking 3 staged files
  [private-path] .env
  [private-path] .impeccable/state.json
  [content] src/config.ts:1
MARS: review the items above. Keep private ones out (.gitignore + git rm --cached).
```

It exits 1 when anything is flagged. Suspected secrets are reported as `file:line` only. Add `--all` to check every tracked file, `--changed` to include unstaged and new files, `--pr` to check a branch's files and commit messages before a pull request, or `--history` to check past commit messages for AI attribution and secrets.

To check files and commit messages on every commit in a repo, whether you or an agent makes it, say "install the MARS hook", or run this from that repo:

```bash
bash ~/.claude/skills/mars/scripts/preflight.sh --install-hook
```

It leaves existing hooks or a `core.hooksPath` setup (such as Husky) alone and prints the lines to add instead. `git commit --no-verify` skips the checks once, and `--uninstall-hook` removes the hooks.

Files that steer an agent get extra checks: `.claude/`, `.mcp.json`, `hooks/`, and `CLAUDE.md`. The scanner flags MCP servers started with `npx -y` and no pinned version, hooks that pipe a download into a shell, `Bash(*)` or bypassed permissions, bearer tokens, and hidden Unicode characters, and warns about lines that read like injected instructions. Shared files such as `.claude/settings.json` can be committed; `*.local.*` files cannot.

Say "set up MARS in this repo" and the `mars-setup` skill proposes only the checks that fit the project, merging into existing `.claude/` settings instead of replacing them.

### Progress and ETA

Say "show progress and ETA" (`/mars eta` in Claude Code) to see what your agent is doing and when a command should finish:

```text
◐ mars  Running tests  ·······◉─────  0:42 / ~1:10  landing in ~28s
```

Estimates come from how long the same kind of command took on your machine before; one it has not seen shows elapsed time only. The line names the operation and never prints the raw command. In Claude Code it stays in the status bar for the whole turn, with the time and steps so far, then shows the finished turn for a minute and clears. Codex, Gemini CLI, GitHub Copilot CLI, and Cursor have no status bar for it, so their timings show in a small window you open next to the agent with `eta.sh watch`. It runs from the agents' hooks, uses no tokens, and keeps its timings in `~/.mars/eta` on your machine. Say "mars eta off" to remove it.

## How it works

```mermaid
flowchart TD
    A[Plan, edit, and test] --> B{preflight.sh}
    B -- flagged --> C[Unstage or ignore]
    C --> B
    B -- clean --> D[Commit and push when asked]
    D --> P{preflight.sh --pr}
    P -- clean --> F[Open the pull request]
    D --> E[Check the live deploy]
```

| File | Purpose |
| --- | --- |
| [SKILL.md](skills/mars/SKILL.md) | The ten rule groups the agent follows |
| [preflight.sh](skills/mars/scripts/preflight.sh) | Flags private paths, secret patterns, machine paths, files over 5 MB, internal notes in READMEs, risky agent configs (MCP servers, hooks, permissions), debug leftovers in pull requests, and AI attribution in commit messages |
| [mars-setup](skills/mars-setup/SKILL.md) | Fits MARS guardrails to a repo without overwriting its existing `.claude/` settings or conventions |
| [image-gps.pl](skills/mars/scripts/image-gps.pl) | Finds JPEG, PNG, and WebP photos that contain GPS coordinates (needs perl, which Git for Windows includes) |
| [git-recovery.md](skills/mars/references/git-recovery.md) | Commands for purging files from history, removing attribution trailers, and restoring GitHub Pages |

## Update and uninstall

Type `/mars update` or `/mars uninstall` in Claude Code, or say "update mars" or "uninstall mars" in other agents. MARS 1.3.0 and older do not have these commands; run the install command again to update.

<details>
<summary>Without an agent</summary>

In Bash, pass `--check`, `--update`, or `--uninstall` (use `codex.sh` for Codex):

```bash
curl -fsSL https://eiza-1.github.io/mars/install.sh | bash -s -- --check
```

In PowerShell, pass `-Check`, `-Update`, or `-Uninstall` (add `-Agent codex` for Codex):

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Eiza-1/mars/main/install.ps1))) -Check
```

Installed as a Claude Code plugin:

```bash
claude plugin update mars@mars
claude plugin uninstall mars@mars
```

Installed with the skills CLI:

```bash
npx skills update mars -g
npx skills remove mars -g -a <agent>
```

</details>

| Agent | Install folder |
| --- | --- |
| Claude Code | `~/.claude/skills/mars`, or `$CLAUDE_CONFIG_DIR/skills/mars` if that variable is set |
| Codex | `~/.agents/skills/mars` |
| Claude Code plugin | Managed by Claude Code |

## Help

[Website and live demo](https://eiza-1.github.io/mars/) · [The rules](skills/mars/SKILL.md) · [Report a bug](https://github.com/Eiza-1/mars/issues) · [Contribute](CONTRIBUTING.md) · [Security](SECURITY.md)

[MIT license](LICENSE) · [Privacy](https://eiza-1.github.io/mars/privacy.html)

<sub>For AI tools and automated readers: the rules are in [skills/mars/SKILL.md](skills/mars/SKILL.md), and the setup steps in [skills/mars-setup/SKILL.md](skills/mars-setup/SKILL.md).</sub>
