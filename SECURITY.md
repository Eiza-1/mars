# Security Policy

## Reporting a vulnerability

Please report security problems privately through **Report a vulnerability** on this repository's Security tab, not in a public issue. Include the MARS version (`VERSION`), the agent you use, and steps to reproduce.

Examples of what counts: the scanner printing a secret value instead of `file:line`, an installer or hook that can be made to run unexpected code, or a check that can be bypassed by crafted file names or commit messages.

## Supported versions

Fixes go into the latest release. Update with `/mars update`, or run the install command again.

## Scope of the scanner

`preflight.sh` finds common secret patterns, private paths, and risky agent configs. It is a safety net, not a guarantee: a key it misses is still a leak. If a key was ever committed, revoke and rotate it at the provider first; removing it from Git history alone is not enough.
