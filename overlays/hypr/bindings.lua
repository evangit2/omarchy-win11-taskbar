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

-- A dispatcher can fail for reasons the pass works around (a window closed
-- under it, a node with nothing to split). Those come back as Lua errors, which
-- would spray the log on every tick, so they are swallowed here.
local function dispatch(dispatcher)
  return pcall(hl.dispatch, dispatcher)
end

-- Even out a crowded workspace as a row of equal columns, staying in tiling.
--
-- Two passes, a tick apart because the second one reads geometry the first one
-- produced:
--
--   1. Lift the windows into one row. Tiling picks each split from the window's
--      aspect ratio, so on a wide screen it builds a grid, and a window stacked
--      under another has no width of its own to widen. Stacked splits are
--      flipped side by side. A flip is kept only if the windows came up *and*
--      none of them was squeezed to a sliver: a squeezed window is clamped too
--      tight to widen again, so a flip that causes one is flipped back and that
--      window left alone.
--   2. Nudge the widths: resizing one window hands the difference to its
--      siblings and leaves the total alone, so moving the window furthest from
--      the average towards it settles on equal widths.
local function equal_columns()
  local workspace = hl.get_active_workspace()

  if not workspace or (tonumber(workspace.id) or 0) < 1 then
    return
  end

  local workspace_id = tostring(workspace.id)
  local previous = hl.get_active_window()
  local rejected = {}
  local pending = nil
  local steps = 0

  local function windows()
    local list = {}

    for _, window in ipairs(hl.get_workspace_windows(workspace_id)) do
      local grouped = type(window.grouped) == "table" and #window.grouped > 0
      if not window.floating and (window.fullscreen or 0) == 0 and not grouped then
        table.insert(list, window)
      end
    end

    table.sort(list, function(a, b) return a.at.x < b.at.x end)
    return list
  end

  -- How far the windows reach below the top edge: zero when they sit in one row.
  local function spread(list)
    local top = math.huge
    for _, window in ipairs(list) do
      top = math.min(top, window.at.y)
    end

    local sum = 0
    for _, window in ipairs(list) do
      sum = sum + (window.at.y - top)
    end

    return sum
  end

  local function by_address(list, address)
    for _, window in ipairs(list) do
      if window.address == address then
        return window
      end
    end
  end

  -- The narrowest window in the row: a flip that lifts the windows can also
  -- squeeze one of them to a sliver, and a squeezed window cannot be widened
  -- back afterwards, so a flip like that is not worth keeping.
  local function narrowest(list)
    local width = math.huge
    for _, window in ipairs(list) do
      width = math.min(width, window.size.x)
    end
    return width
  end

  local function finish()
    if previous then
      dispatch(hl.dsp.focus({ window = previous }))
    end
  end

  local function step()
    steps = steps + 1

    if steps > 120 then
      return finish()
    end

    local list = windows()
    if #list < 2 then
      return finish()
    end

    -- Judge the flip made last tick: keep it if the windows came up without
    -- crushing one of them, undo it and leave that window alone if not.
    if pending then
      if spread(list) < pending.spread and narrowest(list) > 60 then
        pending = nil
      else
        rejected[pending.address] = true
        local window = by_address(list, pending.address)

        if window then
          dispatch(hl.dsp.focus({ window = window }))
          dispatch(hl.dsp.layout("togglesplit"))
        end

        pending = nil
        hl.timer(step, { type = "oneshot", timeout = 30 })
        return
      end
    end

    -- Lift anything still stacked into its own column.
    local current = spread(list)

    if current > 4 then
      local lowest = nil
      for _, window in ipairs(list) do
        if not rejected[window.address] and (not lowest or window.at.y > lowest.at.y) then
          lowest = window
        end
      end

      if lowest then
        dispatch(hl.dsp.focus({ window = lowest }))
        dispatch(hl.dsp.layout("togglesplit"))
        pending = { address = lowest.address, spread = current }
        hl.timer(step, { type = "oneshot", timeout = 30 })
        return
      end
    end

    -- Even widths: resizing one window hands the difference to its siblings and
    -- leaves the total alone, so moving the window furthest from the average
    -- towards it settles on equal widths.
    local total = 0
    for _, window in ipairs(list) do
      total = total + window.size.x
    end

    local average = total / #list
    local pick, delta = nil, 0

    for _, window in ipairs(list) do
      local difference = average - window.size.x
      if math.abs(difference) > math.abs(delta) then
        pick, delta = window, difference
      end
    end

    if not pick or math.abs(delta) < 3 then
      return finish()
    end

    dispatch(hl.dsp.focus({ window = pick }))
    dispatch(hl.dsp.window.resize({ window = pick, x = math.floor(delta), y = 0, relative = true }))
    hl.timer(step, { type = "oneshot", timeout = 25 })
  end

  step()
end

o.bind("SUPER + SHIFT + L", "Equal columns", equal_columns)

