#!/usr/bin/env bash
set -euo pipefail
LABEL="com.rajatasusual.afm-server"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || true
rm -f "$PLIST"
echo "Unregistered $LABEL. Logs and repository files were retained."
