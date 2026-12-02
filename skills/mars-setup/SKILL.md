---
name: mars-setup
description: Use automatically when setting up, initializing, or selectively rolling out MARS or Claude Code guardrails in a repository. Inspects stack, git cadence, and existing .claude/ configs to apply only matching rules, hooks, and PR checks without overwriting team conventions.
---

# MARS Selective Rollout & Repo Audit

Audit the repository before scaffolding any files:
1. Inspect Context: Check language/framework, repo size, CI setup, and existing .claude/, .mcp.json, or CLAUDE.md files. Run `preflight.sh --all` from the `mars` skill next to this one (`../mars/scripts/preflight.sh` from this skill's folder; fallback `~/.claude/skills/mars/scripts/preflight.sh`) to baseline secrets and agent-config risks.
2. Propose Minimal Fit: Recommend only the guardrails that match the project's maturity (secret and hygiene checks for small utilities; PR diff checks, hooks, and release workflows for active apps and libraries).
3. Preserve Conventions: Merge into existing .claude/ settings without overwriting team rules, commit formats, or CI pipelines unless explicitly requested.
