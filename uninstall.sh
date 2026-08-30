#!/usr/bin/env bash
# Remove Quicksearch cleanly: drop the managed keybinding, then the plugin.
# Run this BEFORE `omarchy plugin remove` — once the plugin dir is gone,
# scripts/bindings.py goes with it and the keybinding block is orphaned.
set -euo pipefail

PLUGIN_ID="io.github.equa-tory.quicksearch"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Removing the managed keybinding"
python3 "$HERE/scripts/bindings.py" remove || true

echo "==> Removing the plugin"
omarchy plugin remove "$PLUGIN_ID" --yes

echo
echo "Done. ~/.config/omarchy/quicksearch.json was left in place — delete it"
echo "yourself if you want the settings gone too."
