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
cp overlays/omarchy/shell.toml "$HOME/.config/omarchy/shell.toml"
# shell.json is handled below so a re-run keeps the user's position/background.
mkdir -p "$HOME/.local/bin"
cp scripts/omarchy-minimize-hovered "$HOME/.local/bin/omarchy-minimize-hovered"
chmod +x "$HOME/.local/bin/omarchy-minimize-hovered"
cp scripts/omarchy-taskbar-position "$HOME/.local/bin/omarchy-taskbar-position"
chmod +x "$HOME/.local/bin/omarchy-taskbar-position"

# shell.json wins over the overlay: never clobber position/background,
# pinned apps, or tray contents. Only a fresh install gets glassy backgrounds.
if [[ -f $BACKUP/omarchy/shell.json ]]; then
  jq -s '
    .[0] as $overlay | .[1] as $existing
    | $overlay
    | .bar.position = ($existing.bar.position // .bar.position)
    | .bar.background = ($existing.bar.background // .bar.background)
    | .bar.layout = ($existing.bar.layout // .bar.layout)
    | .dock.position = ($existing.dock.position // .dock.position)
    | .dock.background = ($existing.dock.background // .dock.background)
    | .dock.visibility = ($existing.dock.visibility // .dock.visibility)
    | .dock.pinned = ($existing.dock.pinned // .dock.pinned)
    | .plugins = ($existing.plugins // .plugins)
    | .disabledPlugins = ($existing.disabledPlugins // .disabledPlugins)
  ' overlays/omarchy/shell.json "$BACKUP/omarchy/shell.json" >"$HOME/.config/omarchy/shell.json"
  echo "Kept your shell.json position/background/layout/pins; overlay only filled gaps."
  # Hyprland blur toggles are in ~/.local/state, not the backup. Re-sync them.
  keep_bar_bg=$(jq -r '.bar.background // "glassy"' "$BACKUP/omarchy/shell.json")
  keep_dock_bg=$(jq -r '.dock.background // "glassy"' "$BACKUP/omarchy/shell.json")
  omarchy bar background "$keep_bar_bg" >/dev/null 2>&1 || true
  omarchy dock background "$keep_dock_bg" >/dev/null 2>&1 || true
else
  cp overlays/omarchy/shell.json "$HOME/.config/omarchy/shell.json"
fi

omarchy plugin disable omarchy.dock >/dev/null 2>&1 || true
omarchy plugin enable win11.dock >/dev/null 2>&1 || true

hyprctl reload >/dev/null 2>&1 || true
omarchy restart shell >/dev/null 2>&1 || true
echo "Installed. Backup at $BACKUP — uninstall with: ./uninstall.sh $BACKUP"
