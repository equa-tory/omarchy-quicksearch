#!/usr/bin/env bash
# Enable Quicksearch and bind it to a key. Safe to re-run.
#
#   ./install.sh                 # enable + bind ALT + SPACE
#   ./install.sh "SUPER + SLASH" # enable + bind a key of your choice
#
# This does not run as root and touches only:
#   - ~/.config/omarchy/shell.json     (via `omarchy plugin enable`)
#   - ~/.config/hypr/bindings.lua      (via scripts/bindings.py, with a backup)
set -euo pipefail

PLUGIN_ID="io.github.equa-tory.quicksearch"
KEY="${1:-ALT + SPACE}"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v omarchy >/dev/null; then
  echo "omarchy not found on PATH — is this an Omarchy system?" >&2
  exit 1
fi

echo "==> Discovering plugin"
omarchy-shell shell rescanPlugins || true

echo "==> Enabling $PLUGIN_ID"
omarchy plugin enable "$PLUGIN_ID"

echo "==> Binding \"$KEY\""
python3 "$HERE/scripts/bindings.py" set "$KEY"

cat <<EOF

Done. Press "$KEY" to open Quicksearch.

  - Type and press Enter to search with the default engine.
  - Start with a bang ("v cats", "g rust traits") to hit that quicklink.
  - Ctrl+Enter forces the default engine; Ctrl+, or the gear opens Settings.

Config lives at ~/.config/omarchy/quicksearch.json (hot-reloaded on save).
Change the key later with:  python3 "$HERE/scripts/bindings.py" set "SUPER + P"
EOF
