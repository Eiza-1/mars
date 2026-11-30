#!/usr/bin/env bash
# Short link to the real installer: https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh
set -euo pipefail
curl -fsSL https://raw.githubusercontent.com/Eiza-1/mars/main/install.sh | bash -s -- --agent codex "$@"
