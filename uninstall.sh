#!/usr/bin/env bash
# Removes the status line files from ~/.claude and drops the statusLine setting.
set -euo pipefail
CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE_DIR/settings.json"

rm -f "$CLAUDE_DIR/statusline-command.sh" "$CLAUDE_DIR/billing-fetch.py" /tmp/cc-billing-cache.json
if [ -f "$SETTINGS" ]; then
  cp "$SETTINGS" "$SETTINGS.bak"
  jq 'del(.statusLine)' "$SETTINGS.bak" > "$SETTINGS"
fi
echo "Uninstalled. Previous settings saved to $SETTINGS.bak"
