#!/bin/bash
# Install thin-orchestrator-gemini as an agy plugin: ~/.gemini/config/plugins/thin-orchestrator-gemini/
# (skill + hydrogen-builder subagent). Usage: ./install.sh [HOME_DIR]   (default: $HOME; give another home to install for an isolated agy account)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
home=${1:-$HOME}
dest=$home/.gemini/config/plugins/thin-orchestrator-gemini
mkdir -p "$dest"
rm -rf "$dest/agents" "$dest/skills"
cp -R "$here/plugin.json" "$here/agents" "$here/skills" "$dest/"
echo "installed to $dest"
if command -v agy >/dev/null 2>&1; then
  HOME=$home agy plugin validate "$dest" || { echo "validation failed" >&2; exit 1; }
  HOME=$home agy plugin enable thin-orchestrator-gemini 2>&1 | tail -1 || true
fi
