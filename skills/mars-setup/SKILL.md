---
name: mars-setup
description: Use automatically when setting up, initializing, or selectively rolling out MARS or Claude Code guardrails in a repository ("set up mars here", "add guardrails to this repo"). Inspects stack, git cadence, and existing .claude/ configs to apply only matching rules, hooks, and PR checks without overwriting team conventions.
---

# MARS Selective Rollout & Repo Audit

Audit the repository before scaffolding any files:
1. Inspect Context: Check language/framework, repo size, CI setup, and existing .claude/, .mcp.json, or CLAUDE.md files. Run `preflight.sh --all` from the `mars` skill next to this one (`../mars/scripts/preflight.sh` from this skill's folder; fallback `~/.claude/skills/mars/scripts/preflight.sh`) to baseline secrets and agent-config risks.
2. Propose Minimal Fit: Recommend only the guardrails that match the project's maturity (secret and hygiene checks for small utilities; PR diff checks, hooks, and release workflows for active apps and libraries).
3. Preserve Conventions: Merge into existing .claude/ settings without overwriting team rules, commit formats, or CI pipelines unless explicitly requested.
4. Apply on Approval: Show the proposed list as labeled options and apply only what the user picks:
   - Local hook: `preflight.sh --install-hook`. It refuses to replace existing hooks; relay what it prints.
   - Attribution: in `.claude/settings.json`, set `"attribution": {"commit": "", "pr": "", "sessionUrl": false}`, keeping every other key.
   - CI check: a job step that runs `preflight.sh --pr "origin/<base>"` on pull requests, with `fetch-depth: 0` on checkout, added to the existing workflow rather than a new one when possible. The script must be vendored into the repo for CI to reach it; say so and ask before copying it.
   - Ignore rules: add missing entries for local env files, `*.local.*`, `CLAUDE.local.md`, and design-tool folders to `.gitignore`.
5. Report: List what was applied, what was skipped and why, and the one command to undo each change. Commit nothing unless asked.
