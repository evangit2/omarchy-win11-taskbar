-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable only the preinstalled app/webapp bindings, set this in the same
-- place in ~/.config/hypr/hyprland.lua:
--   omarchy_preinstalled_bindings = false

-- Add a new binding. xdg-terminal-exec opens the default terminal.
-- o.bind("SUPER + SHIFT + R", "SSH", "xdg-terminal-exec -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })

-- Windows-style snip: drag to select a region, release to copy image to clipboard.
-- (Replaces the default Google Maps webapp on SUPER + SHIFT + S.)
o.rebind("SUPER + SHIFT + S", "Snip to clipboard", "omarchy capture screenshot region copy")

-- SUPER + SHIFT + DOWN intentionally left as the default "Swap window down"
-- so Shift+Arrow always swaps on the same screen, and moving a window to
-- another monitor is always SUPER + SHIFT + CTRL + Arrow (all directions).

-- Swap the two halves of the focused window's split (e.g. move the big
-- half to the other side) without swapping the apps between slots.
-- SUPER + J toggles split orientation; this mirrors the split instead.
o.bind("SUPER + SHIFT + J", "Swap split halves", hl.dsp.layout("swapsplit"))

-- macOS-style minimize: SUPER + D minimizes the window under the cursor
-- (focused window if the cursor is over wallpaper/no window) to the dock.
-- SUPER + M keeps the default "minimize focused window" behavior.
o.bind("SUPER + D", "Minimize hovered window to dock", "omarchy-minimize-hovered")

-- SUPER + Q keeps the default close-window behavior; SUPER + D above
-- minimizes to the dock.
