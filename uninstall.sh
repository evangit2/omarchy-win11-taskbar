#!/bin/bash
# Restore a backup made by install.sh: ./uninstall.sh <backup-dir>
set -euo pipefail
BACKUP="${1:?usage: uninstall.sh <backup-dir>}"

restore() {
  local src="$BACKUP/$1" dst="$HOME/.config/$2"
  if [[ -f $src ]]; then
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    echo "restored $dst"
  else
    echo "no backup for $dst (skipped)"
  fi
}
restore hypr/bindings.lua hypr/bindings.lua
restore hypr/looknfeel.lua hypr/looknfeel.lua
restore hypr/monitors.lua hypr/monitors.lua
restore hypr/input.lua hypr/input.lua
restore omarchy/shell.json omarchy/shell.json
restore omarchy/shell.toml omarchy/shell.toml
rm -rf "$HOME/.config/omarchy/plugins/win11.dock" \
       "$HOME/.config/omarchy/plugins/win11.tray" \
       "$HOME/.config/omarchy/plugins/win11.tailscale" \
       "$HOME/.config/omarchy/plugins/win11.camera" \
       "$HOME/.config/omarchy/plugins/win11.keyboard-layout" \
       "$HOME/.config/omarchy/plugins/win11.agents" \
       "$HOME/.config/omarchy/plugins/win11.bluetooth" \
       "$HOME/.config/omarchy/plugins/win11.mv7plus" \
       "$HOME/.config/omarchy/plugins/win11.network" \
       "$HOME/.config/omarchy/plugins/win11.monitor" \
       "$HOME/.config/omarchy/plugins/win11.power" \
       "$HOME/.config/omarchy/plugins/win11.workspaces"
rm -f "$HOME/.local/bin/omarchy-minimize-hovered" "$HOME/.local/bin/omarchy-taskbar-position"
omarchy plugin enable omarchy.dock >/dev/null 2>&1 || true
hyprctl reload >/dev/null 2>&1 || true
omarchy restart shell >/dev/null 2>&1 || true
echo "Restored from $BACKUP"
