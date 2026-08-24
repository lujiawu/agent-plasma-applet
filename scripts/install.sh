#!/usr/bin/env bash
# Install or upgrade the Agent Status plasmoid.
#
# The package source lives in package/ (NOT the repo root). kpackagetool6 refuses
# to install when the source directory is the same as the install target and can
# lock the shell's cwd (NotFound: FileSystem.access). Always run from package/.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
PACKAGE_DIR="$(cd "$SCRIPT_DIR/../package" && pwd)"

chmod +x "$PACKAGE_DIR/contents/code/opencode-status"
chmod +x "$PACKAGE_DIR/contents/code/opencode-tokens"
chmod +x "$PACKAGE_DIR/contents/code/opencode-usage"

if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "kpackagetool6 not found; install plasma-sdk or kpackagetool6 first" >&2
    exit 1
fi

# Upgrade if already installed, otherwise install.
if kpackagetool6 --type Plasma/Applet --upgrade "$PACKAGE_DIR" >/dev/null 2>&1; then
    echo "Upgraded org.kde.plasma.systemmonitor.agents"
else
    kpackagetool6 --type Plasma/Applet --install "$PACKAGE_DIR"
    echo "Installed org.kde.plasma.systemmonitor.agents"
fi

echo "Helper perms:"
ls -l "$PACKAGE_DIR/contents/code/opencode-status"
