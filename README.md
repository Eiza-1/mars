# MARS

<img src="docs/banner.svg" alt="MARS wordmark beside a rust-colored planet" width="100%">

An Agent Skill that holds coding agents to small diffs and verified work, and keeps secrets, private files, risky agent configs, and AI signatures out of your repo.

MARS works with Claude Code, Codex, Cursor, and other agents that read skills. It is for developers whose repos are read by other people, such as clients, reviewers, or open-source users, and who want an agent's work to read like their own. This repository holds the rules, the scanner, the installers, and the website.

- Plans before non-trivial edits and changes only the lines the task needs
- Scans staged files, whole branches before a pull request, and agent configs such as MCP servers, hooks, and permissions; secret values are never printed
- Commits in your repo's style under your name, with no AI co-author lines
- Undoes safely: `git revert` on shared branches, and a backup branch before any history rewrite
- Checks the pipeline and the live URL after a push
- Optional commit hook, and a `mars-setup` skill to fit the checks to an existing repo

[Website and live demo](https://eiza-1.github.io/mars/) | [Read the rules](skills/mars/SKILL.md)

## Install

Pick one method. Installing MARS twice in the same agent loads its rules twice.

**Claude Code plugin**, typed inside Claude Code:

```text
/plugin marketplace add Eiza-1/mars
/plugin install mars@mars
```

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
|  | "check this branch before the PR" | Ask the agent | Changed files and messages checked, plus debug leftovers |
| **Present** | "polish this repo" | `/mars polish` | A clearer README, description, and topics |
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

Say "show progress and ETA" (`/mars eta` in Claude Code) to see what your agent is running and when it should finish:

```text
◐ mars  npm test  ·······◉─────  0:42 / ~1:10  landing in ~28s
```

Estimates come from how long the same command took on your machine before; a command it has not seen shows elapsed time only. In Claude Code the line appears in the status bar while a command runs and clears when it ends. Codex, Gemini CLI, GitHub Copilot CLI, and Cursor have no status bar for it, so their timings show in a small window you open next to the agent with `eta.sh watch`. It runs from the agents' hooks, uses no tokens, and keeps its timings in `~/.mars/eta` on your machine. Say "mars eta off" to remove it.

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

## Working on MARS

The rules are Markdown and the scripts are POSIX bash and perl, so there is no build step except for the directory edition.

| Folder | What it holds |
| --- | --- |
| `skills/mars/` | The skill: rules, scanner, and recovery reference |
| `skills/mars-setup/` | The setup skill, installed alongside `mars` |
| `directory/` | MARS Conduct, the text-only edition for Anthropic's plugin directory, generated by `build-directory.pl`; do not edit it by hand |
| `docs/` | The website on GitHub Pages, including the short-link installers |
| `install.sh`, `install.ps1` | The script installers |
| `.claude-plugin/` | Plugin and marketplace manifests |

Before opening a pull request, run these from the repo root. GitHub Actions runs the same checks on every push and pull request.

```bash
for f in skills/mars/scripts/preflight.sh install.sh; do bash -n "$f"; done
perl build-directory.pl --check
bash skills/mars/scripts/preflight.sh --all
bash skills/mars/scripts/preflight.sh --pr
```

Keep `VERSION`, `.claude-plugin/plugin.json`, and `.claude-plugin/marketplace.json` on the same version, and run `perl build-directory.pl` after changing `SKILL.md`, `git-recovery.md`, `VERSION`, or `LICENSE`.

## License

[MIT](LICENSE)
