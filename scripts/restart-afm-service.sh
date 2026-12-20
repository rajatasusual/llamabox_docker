#!/usr/bin/env bash
set -euo pipefail
LABEL="com.rajatasusual.afm-server"
launchctl kickstart -k "gui/$(id -u)/$LABEL"
echo "Restart requested for $LABEL"
