#!/bin/bash
# Install the Win11 unified taskbar overlays into ~/.config.
# Backs up everything it overwrites first. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")"

STAMP=$(date +%Y%m%d-%H%M%S)
BACKUP="$HOME/.config/omarchy/backups/win11-taskbar-$STAMP"
mkdir -p "$BACKUP/hypr" "$BACKUP/omarchy"

backup() {
  local src="$1" dst="$2"
  [[ -f $src ]] && cp "$src" "$BACKUP/$dst" || true
}
backup "$HOME/.config/hypr/bindings.lua" hypr/bindings.lua
backup "$HOME/.config/hypr/looknfeel.lua" hypr/looknfeel.lua
backup "$HOME/.config/hypr/monitors.lua" hypr/monitors.lua
backup "$HOME/.config/hypr/input.lua" hypr/input.lua
backup "$HOME/.config/omarchy/shell.json" omarchy/shell.json
backup "$HOME/.config/omarchy/shell.toml" omarchy/shell.toml
echo "Backup: $BACKUP"

cp overlays/hypr/*.lua "$HOME/.config/hypr/"
mkdir -p "$HOME/.config/omarchy/plugins"
cp -r overlays/omarchy/plugins/win11.* "$HOME/.config/omarchy/plugins/"
cp overlays/omarchy/shell.json "$HOME/.config/omarchy/shell.json"
cp overlays/omarchy/shell.toml "$HOME/.config/omarchy/shell.toml"
mkdir -p "$HOME/.local/bin"
cp scripts/omarchy-minimize-hovered "$HOME/.local/bin/omarchy-minimize-hovered"
chmod +x "$HOME/.local/bin/omarchy-minimize-hovered"

omarchy plugin disable omarchy.dock >/dev/null 2>&1 || true
omarchy plugin enable win11.dock >/dev/null 2>&1 || true

hyprctl reload >/dev/null 2>&1 || true
omarchy restart shell >/dev/null 2>&1 || true
echo "Installed. Backup at $BACKUP — uninstall with: ./uninstall.sh $BACKUP"
