# Omarchy Win11 Taskbar

A Windows 11-style bottom taskbar for [Omarchy](https://omarchy.org) / Hyprland:
workspaces on the left, the full Omarchy app dock centered in the same row,
clock + volume + battery on the right, everything else in an expandable tray.

![Desktop with unified bottom taskbar](screenshots/desktop-wide.png)

![Laptop display, collapsed tray](screenshots/desktop-laptop.png)

## What you get

- **One row, one height.** The bottom bar grows to fit the original dock icons
  at full size (68px). A single exclusive zone — windows never overlap it and
  never resize when apps open, close, or the tray expands.
- **Original dock, in-row.** All pinned apps, running-app indicators, apps
  grid button, drag reorder, right-click menus — unchanged, just moved into
  the bar band and centered on the physical monitor.
- **Reactive fit (per monitor).** The dock measures live tray width: spacing
  shrinks first, then icon size, then an overflow menu — and reverses when
  space returns. On wide displays it stays perfectly centered and stationary.
- **Expandable tray.** Nonessential widgets (Bluetooth, network, display,
  camera, …) live in the tray drawer. Wide displays show them inline;
  small displays collapse them behind the `<` chevron until hover — and the
  dock slides/shrinks in lockstep (200ms) so nothing ever overlaps.
- **Lockstep animation.** Tray width is published synchronously per reveal
  frame; the dock tracks it frame-by-frame. No lag, no jump after the slide.
- **Per-screen panels.** Clicking a widget on one monitor never expands
  another monitor's tray.
- **Comfort bindings.** `SUPER+D` minimizes the window under your cursor,
  `SUPER+M` minimizes the focused window, `SUPER+SHIFT+L` pours a crowded
  workspace into one row of equal-width columns (`||||`), plus the stock
  Omarchy set.

## Requirements

- Omarchy (recent, with the Quickshell shell + plugin system)
- Hyprland (Lua config era, as shipped by Omarchy)

No machine-specific assumptions: every threshold derives from live monitor
size/scale, theme tokens (`Style.bar`, font scale), and measured widget
widths. Works on laptops, ultrawides, and multi-monitor setups.

## Install

```bash
git clone https://github.com/evangit2/omarchy-win11-taskbar.git
cd omarchy-win11-taskbar
./install.sh
```

The installer:

1. Backs up your current `~/.config/hypr/{bindings,looknfeel,monitors,input}.lua`,
   `~/.config/omarchy/shell.json`, and `~/.config/omarchy/shell.toml`
   to `~/.config/omarchy/backups/win11-taskbar-<timestamp>/`.
2. Copies the overlays in `overlays/hypr/` and `overlays/omarchy/` over yours.
3. Installs `scripts/omarchy-minimize-hovered` and
   `scripts/omarchy-taskbar-position` to `~/.local/bin/`. On re-runs your
   existing `shell.json` position/background/layout/pins win over the
   overlay (no more clobbering) and its glassy blur toggles are re-synced.
4. Reloads Hyprland and restarts the shell.

Uninstall with `./uninstall.sh <backup-dir>` (restores the backup).

### Manual install

Copy `overlays/hypr/*.lua` to `~/.config/hypr/`, merge
`overlays/omarchy/shell.json` + `shell.toml` into `~/.config/omarchy/`
(keep your bar `position`/`background` if you prefer), copy
`overlays/omarchy/plugins/win11.*` to `~/.config/omarchy/plugins/`, then:

```bash
omarchy plugin enable win11.dock   # replaces omarchy.dock
omarchy plugin disable omarchy.dock
hyprctl reload && omarchy restart shell
```

## Layout

| Section | Contents |
|---|---|
| Left | Workspace indicators |
| Center | Full app dock (pinned + running + apps grid), centered |
| Right | Tray chevron → expandable drawer (Bluetooth, network, display, camera, keyboard layout, agents, Tailscale, monitor, …), volume, battery, clock (`Sun 13 Dec 9:19 PM`) |

## Keybindings (added)

| Keys | Action |
|---|---|
| `SUPER+D` | Minimize window under cursor to dock |
| `SUPER+M` | Minimize focused window to dock (stock) |
| `SUPER+SHIFT+S` | Snip region to clipboard |
| `SUPER+SHIFT+J` | Swap split halves |
| `SUPER+SHIFT+L` | Equal columns (one row, equal widths, stays tiling) |
| `SUPER+F` / `SUPER+ALT+F` / `SUPER+CTRL+F` | Fullscreen / maximized / tiled-fullscreen |
| `SUPER+SHIFT+SPACE` | Toggle top/bottom bar |

Run `SUPER+K` or `omarchy menu keybindings --print` for the full list.

## Customizing

- **Pinned apps:** `omarchy dock pinned` (dock right-click → Keep in dock works too)
- **Bar height:** `[bar] size-horizontal` in `~/.config/omarchy/shell.toml`
  (theme-token units; 58 ≈ 68px at base font 14)
- **Clock format:** `omarchy bar set omarchy.clock format "ddd h:mm AP"`
- **Tray contents:** `omarchy bar move <id> tray` / `omarchy bar move <id> right`

## Moving the taskbar to the right (and back)

```bash
omarchy-taskbar-position right    # taskbar on the right edge
omarchy-taskbar-position bottom   # and back
omarchy-taskbar-position toggle   # flip between the two
omarchy-taskbar-position          # just print where it is
```

**Your theme is never touched by moving.** Colours live in the theme
(`colors.toml` → shell surfaces) and survive any position; moving only
changes `bar.position` / `dock.position` in `~/.config/omarchy/shell.json`.
The script moves bar and dock together, re-asserts the glassy
(transparent, blurred) background, and retunes the two side-dependent
bits: `gaps_out` in `~/.config/hypr/looknfeel.lua` and
`[bar] size-vertical` in `~/.config/omarchy/shell.toml`.

On the side, space is tight, so it stays compact by design:

- **Desktops 1–5 only** (`win11.workspaces` clone shows slots 1–5; 6+ stay
  reachable by keyboard; cells are iconSlot-tall on a side bar). The active desktop's cell shows the layout glyph.
- **Tray widgets fold away.** On a vertical bar the tray starts collapsed
  (just the chevron + pinned icons); hover (or open a panel) slides the
  drawer in with the lockstep animation, and the dock shrinks/shifts in
  sync. Widgets that don't fit hide until you need them — that's expected.
- The dock fit measures along the screen **height** when vertical (icons
  shrink, then overflow to the apps-button menu). The layer is full-height
  so the column is never clipped.

What breaks if you skip it:

- `omarchy bar position right` **alone**: the bar goes vertical but stays
  thin (default `size-vertical`), and the dock stays at the bottom.
  Transparency is *not* lost by moving — but if the glassy look is gone,
  fix it with `omarchy bar background glassy` (also recreates the Hyprland
  `bar-glassy.lua` / `dock-glassy.lua` toggles; hand-editing `shell.json`
  does not). Re-running `install.sh` used to clobber your
  position/background/layout — it now preserves them; see below.
- **Background cycling:** `omarchy theme set <current theme>` cycles to the
  next theme wallpaper. Your cat wallpaper comes back with
  `omarchy theme bg set <path>` (and is remembered per theme in
  `~/.local/state/omarchy/theme-backgrounds/<slug>`).

## Notes / compatibility

- Based on stock Omarchy plugins cloned and patched (dock, tray, and the
  panel widgets). Upstream updates to those plugins won't flow in automatically;
  re-clone and re-apply, or diff against `overlays/omarchy/plugins/`.
- The dock clone declares the `menu` kind so the scoped shell grants it the
  app library (this is what powers the apps grid search).
- Tray↔dock coordination uses a tiny per-screen state file the tray writes
  (`~/.local/state/omarchy/traywidth/<screen>.txt`); one `FileView` watcher
  per screen (created by `Variants` over `Quickshell.screens`) feeds the
  dock's reactive fit. The tray writes with `FileView` + `atomicWrites` —
  no shell processes, no polling, no shared temp file — and re-resolves
  its screen on window changes, so a screen whose file is missing at boot
  (e.g. a secondary laptop panel) still publishes and its dock still
  moves on hover. Height and exclusive zone never change during
  interaction.

## License

MIT. Not affiliated with Omarchy, Microsoft, or Windows. Windows/Win11 marks
belong to their owners; this is a layout homage for Omarchy users who miss it.
