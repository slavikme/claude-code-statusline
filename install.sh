#!/usr/bin/env bash
# Installs the status line into ~/.claude and wires it into Claude Code's settings.
#
#   ./install.sh          copy files into ~/.claude (default)
#   ./install.sh --link   symlink files into ~/.claude (for development: edits in the repo apply immediately)
#   ./install.sh --help
set -euo pipefail

CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE_DIR/settings.json"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="copy"

case "${1:-}" in
  --link) MODE="link" ;;
  --help|-h) sed -n '2,7p' "$0"; exit 0 ;;
  "") ;;
  *) echo "unknown option: $1" >&2; exit 2 ;;
esac

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing dependency: $1" >&2; exit 1; }; }
need jq
need python3

mkdir -p "$CLAUDE_DIR"
for f in statusline-command.sh billing-fetch.py; do
  if [ "$MODE" = "link" ]; then
    ln -sfn "$SRC_DIR/$f" "$CLAUDE_DIR/$f"
  else
    cp "$SRC_DIR/$f" "$CLAUDE_DIR/$f"
  fi
  chmod +x "$CLAUDE_DIR/$f"
done

# Register the status line command in settings.json (creating the file if needed).
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.bak"
jq '.statusLine = {"type": "command", "command": "bash ~/.claude/statusline-command.sh"}' "$SETTINGS.bak" > "$SETTINGS"

ver=$(grep -m1 '^STATUSLINE_VERSION=' "$SRC_DIR/statusline-command.sh" | cut -d'"' -f2)
echo "Installed claude-code-statusline v${ver} (${MODE}) into $CLAUDE_DIR"
echo "Previous settings saved to $SETTINGS.bak. Restart Claude Code (or start a new session) to see it."
if ! command -v security >/dev/null 2>&1; then
  echo "note: 'security' (macOS keychain) not found; the spend and model-scoped limits will not be shown."
fi
