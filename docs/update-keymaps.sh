#!/usr/bin/env bash
# Regenerate the keymap reference in this directory from the live config:
#   docs/keymaps.html, and docs/keymaps.pdf if LibreOffice is installed.
# Run it after changing keymaps or plugins; scripts/update-config.sh runs it too.
# The generated files are not in git: each machine builds its own.
set -euo pipefail
cd "$(dirname "$0")/.."
# -V1 lets Neovim record the file and line that defined each mapping
exec nvim --headless -V1 -c "luafile scripts/keymaps.lua"
