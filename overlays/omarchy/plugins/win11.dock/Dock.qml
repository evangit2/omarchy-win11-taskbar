import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "DockModel.js" as DockModel

// An app dock: pinned apps, running apps, and a grid of every app. A floating
// workspace has no tiles to hand the apps out, so the dock is a place to find
// them there. Tiled workspaces get it too, unless turned off. It stays out
// on an empty workspace and hides once there is a window, and it is where
// minimized windows wait.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property var appLibrary: shell ? shell.appLibrary : null
  // win11 unified-taskbar: scoped (cloned) plugins get no shellConfig/
  // defaultsConfig, so read shell.json directly. Watched for live edits.
  property var fileDockConfig: ({})
  property string fileBarPosition: ""
  property var fileDefaultDockConfig: ({})
  FileView {
    id: cfgFile
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    onLoaded: {
      try { var c = JSON.parse(text()); if (c && c.dock) root.fileDockConfig = c.dock; if (c && c.bar) root.fileBarPosition = c.bar.position || "" } catch (e) {}
    }
    onFileChanged: reload()
  }
  FileView {
    id: defFile
    path: "/usr/share/omarchy/config/omarchy/shell.json"
    watchChanges: false
    onLoaded: {
      try { var c = JSON.parse(text()); if (c && c.dock) root.fileDefaultDockConfig = c.dock } catch (e) {}
    }
  }
  readonly property var dockConfig: (shell && shell.shellConfig && shell.shellConfig.dock) ? shell.shellConfig.dock : fileDockConfig
  readonly property var defaultDockConfig: (shell && shell.defaultsConfig && shell.defaultsConfig.dock) ? shell.defaultsConfig.dock : fileDefaultDockConfig

  // --- win11 unified taskbar: reactive fit vs live tray width ---
  // Tray clone publishes ~/.local/state/omarchy/traywidth/<screen>.txt
  // (its live implicitWidth incl. drawer reveal). Per-screen fit:
  // avail = screenW - leftW - trayW - essentialsW; scale shrinks only
  // under pressure, overflow last. Height/exclusive zone constant.
  property var trayWidths: ({})
  // One TrayWidthWatcher per screen, created by the Variants below.
  // (The old 16ms poll spawning a bash loop into /tmp every tick was
  // the reliability hole: it overwrote one shared file non-atomically,
  // raced its own FileView reader, and kept feeding width 0 for any
  // screen whose tray file was missing — e.g. eDP-2 after a reboot,
  // when only DP-2 had been written. Per-screen FileViews watching
  // atomically-written files need no polling and no processes.)

  function trayWidthFor(screenName) {
    var v = trayWidths[String(screenName || "")]
    return v !== undefined ? v : 0
  }

  // Screen names may contain characters that are awkward in file
  // names on some systems; keep the mapping in one place so tray and
  // dock always agree (Tray.qml uses the same sanitize rule).
  function trayFileNameFor(screenName) {
    return String(screenName || "").replace(/[^A-Za-z0-9._-]/g, "_")
  }

  // When a screen goes away its entry lingers; drop it so a later
  // screen reusing the name starts from a fresh width, not a stale one.
  function forgetTrayWidth(screenName) {
    var key = String(screenName || "")
    if (!key || trayWidths[key] === undefined) return
    var next = Object.assign({}, trayWidths)
    delete next[key]
    trayWidths = next
    recomputeFit()
  }

  function setTrayWidth(screenName, w) {
    var key = String(screenName || "")
    if (!key) return
    // win11 move-robust: reject NaN/negative/empty publishes (stale tray file
    // mid-move must not poison overflow math); finer steps animate smoothly.
    if (!(w >= 0)) return
    var cur = trayWidths[key] || 0
    if (Math.abs(cur - w) < 0.5) return
    var next = Object.assign({}, trayWidths)
    next[key] = w
    trayWidths = next
    recomputeFit()
  }

  // Per-screen scale: 1.0 unless this screen's dock overflows its share.
  function fitForScreen(screen) {
    if (!screen) return 1.0
    var fs = Style.fontScale
    // win11 vertical: bar-proportion slots (iconSlot, see DockWindow vdock*)
    // so overflow math matches the rendered column; horizontal keeps stock.
    var baseSlot = root.vertical ? Style.bar.iconSlot : (Math.round(36 * fs) + Math.round(6 * fs) * 2)
    var count = items.length + 1
    var w = Math.round(screen.width || screen.size?.width || 0)
    if (w <= 0) {
      var vals = Quickshell.screens.values
      for (var i = 0; i < vals.length; i++) if (vals[i].name === screen.name) w = Math.round(vals[i].width)
    }
    if (w <= 0) return 1.0
    // win11 vertical: icons NEVER shrink. Tray expand hides tail apps first
    // (overflowCount); scale stays 1.0 so visible icons keep full size.
    if (root.vertical) return 1.0
    var leftW = Style.bar.iconSlot * 4
    var essW = Style.bar.iconSlot * 2 + Math.round(140 * fs) // audio + power + clock (text est.)
    var trayW = trayWidthFor(screen.name)
    var avail = Math.max(180, w - leftW - essW - trayW)
    var full = count * baseSlot
    if (full <= avail) return 1.0
    return Math.max(0.55, avail / full)
  }

  property real unifiedScale: 1.0
  Behavior on unifiedScale {
    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
  }
  property int overflowCount: 0

  function overflowItems() {
    var out = []
    var vis = items.length - overflowCount
    for (var i = Math.max(0, vis); i < items.length; i++) {
      var it = items[i]
      var e = entryFor(it)
      out.push({ key: it.key, name: e ? e.name : it.key, windows: it.windows, pinned: it.pinned })
    }
    return out
  }

  function recomputeFit() {
    var screens = Quickshell.screens.values
    if (!screens.length) return
    var worst = 1.0
    var over = 0
    var fs = Style.fontScale
    // win11 vertical: iconSlot cells (mirrors DockWindow vdockSlot)
    var baseSlot = root.vertical ? Style.bar.iconSlot : (Math.round(36 * fs) + Math.round(6 * fs) * 2)
    var count = items.length + 1
    for (var s = 0; s < screens.length; s++) {
      worst = Math.min(worst, fitForScreen(screens[s]))
      var sc = fitForScreen(screens[s])
      // win11 vertical: budget along the height; tray publishes its height.
      var scrObj = screens[s]
      var alongV = Math.round(scrObj.height || (scrObj.size && scrObj.size.height) || 0) // win11: size.height is physical; height is logical
      var alongW = Math.round((scrObj.size && scrObj.size.width) || scrObj.width || 0)
      var along = root.vertical ? alongV : alongW
      var topReserve = Style.bar.iconSlot * 6 // win11 cohesive: 5 desktops + 1 gap (mirrors DockWindow)
      var botReserve = Style.bar.iconSlot * 4 + Style.font.body * 2 // win11 cohesive: gap + audio/power/tray + clock
      var leftW = Style.bar.iconSlot * 4
      var essW = Style.bar.iconSlot * 2 + Math.round(140 * fs)
      var reserve = root.vertical ? (topReserve + botReserve) : (leftW + essW)
      var avail = Math.max(180, along - reserve - trayWidthFor(screens[s].name))
      // win11 vertical: full-size slots only (hide, never shrink). Horizontal
      // keeps the old min-slot shrink-then-overflow behavior.
      var minSlot = root.vertical ? baseSlot
        : Math.max(16, Math.round(36 * fs * 0.55)) + 2 * Math.max(1, Math.round(6 * fs * 0.82))
      var fits = Math.floor(avail / Math.max(1, minSlot))
      over = Math.max(over, Math.max(0, count - fits))
    }
    var target = root.vertical ? 1.0 : Math.max(0.55, Math.min(1.0, worst)) // win11 vertical: hide apps, don't shrink
    // win11: no deadband — tray hover must animate the dock every step
    unifiedScale = target
    overflowCount = over
  }

  // win11 unified taskbar: the dock FOLLOWS the bar edge. dock.position in
  // shell.json is kept in sync by omarchy-taskbar-position, but if anything
  // moves the bar alone (omarchy bar position, Bar drag, settings), the
  // dock tracks it within a frame instead of stranding at the old edge.
  // Set dock.followBar=false to pin the dock independently.
  readonly property bool followBar: dockConfig.followBar !== false
  // Live bar edge: shell.bar.position (reactive). File fallback reads
  // shell.json's bar.position via cfgFile's full parse — store it alongside.
  readonly property string barPosition: {
    if (shell && shell.bar && shell.bar.position) return DockModel.normalizePosition(String(shell.bar.position))
    var fp = root.fileBarPosition || ""
    return fp ? DockModel.normalizePosition(fp) : ""
  }
  readonly property string position: DockModel.normalizePosition(
    (root.followBar && root.barPosition) ? root.barPosition : dockConfig.position)
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property string visibility: DockModel.normalizeVisibility(dockConfig.visibility, dockConfig.autohide)
  // Auto unless set to glassy or none, or turned on or off as the
  // backdrop it used to be.
  readonly property string background: dockConfig.background || (dockConfig.backdrop === false ? "none" : dockConfig.backdrop === true ? "glassy" : "auto")
  // Hyprland blurs behind the dock only while its toggle follows a dock that is
  // turned on and may show its shelf, so whatever wrote shell.json, the shell
  // brings it along, from its first start onwards.
  readonly property bool blurred: background !== "none" && visibility !== "off"
  onBlurredChanged: Util.execDetached("omarchy-dock sync-glass")

  // A dock being dragged by its apps button: the screen it is on, the edge it
  // would land on, and its size, for the outline that previews the move.
  property var moveScreen: null
  property string moveEdge: ""
  property real moveLength: 0
  property real moveThickness: 0

  // The dock's order for the session, as desktop ids, set when the user moves
  // an app: a drag moves it, and keeping it in the dock puts it at the end. An
  // app the order does not know yet goes at the end. Pins are saved in this
  // order.
  property var order: []

  // A reorder shows at once rather than when the saved config comes back.
  // Pins saved from outside the dock in another order, such as a reset to the
  // defaults, take over from the session's order.
  property var pendingPins: null
  onDockConfigChanged: {
    if (!pendingPins && !DockModel.orderKeepsPins(order, DockModel.pinnedIds(dockConfig, defaultDockConfig))) order = []
    pendingPins = null
  }

  // Entries that can claim a terminal app's window: those run in a terminal,
  // and those that hand the terminal an app id of their own.
  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }

  // Entries that name a web app's window, which can claim that app's other
  // windows.
  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0)
        out.push({ id: entry.id, startupClass: entry.startupClass })
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    var id = DockModel.claimingEntryId(appId, root.terminalEntries) || DockModel.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  // A pinned app that is not installed has nothing to launch, so it is left
  // out until it is. Windows are matched to the desktop entry that claims them.
  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
    var pinned = (root.pendingPins || DockModel.pinnedIds(dockConfig, defaultDockConfig)).filter(function(id) {
      return !!DesktopEntries.byId(id)
    })

    var windows = []
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId) continue
      var workspace = toplevels[i].workspace
      var minimized = !!workspace && DockModel.isMinimizedWorkspace(workspace.name)
      // A dialog belongs to its parent's window and has no place of its own,
      // unless it is minimized: the dock is then the only way back to it.
      if (toplevel.parent && !minimized) continue
      var entry = root.entryForAppId(toplevel.appId)
      windows.push({
        key: entry ? DockModel.standInKey(entry.id, entry.categories, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        minimized: minimized,
        address: toplevels[i].address,
        toplevel: toplevel
      })
    }

    return DockModel.orderItems(DockModel.buildItems(pinned, windows), root.order)
  }

  readonly property var itemsByKey: {
    var byKey = {}
    for (var i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  // The dock's slots follow this model rather than the items list itself, so
  // a slot survives a window opening or closing instead of being rebuilt
  // under the pointer, and a reorder moves slots rather than replacing them.
  property alias itemModel: itemModel

  ListModel { id: itemModel }

  onItemsChanged: { syncItemModel(); recomputeFit() }

  function shownKeys() {
    return root.items.map(function(item) { return item.key })
  }

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    for (var i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      var found = -1
      for (var j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
    root.settleLaunches()
  }

  // An app launched from the dock pulses its dot until a new window of it
  // shows up, a bar panel opens, or ten seconds pass.
  property var launches: ({})
  readonly property int launchTimeout: 10000

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    var next = {}
    var changed = false
    var now = Date.now()
    for (var key in root.launches) {
      var launch = root.launches[key]
      var item = root.itemsByKey[key]
      var windows = item ? item.windows.length : 0
      if (windows > launch.windows || now - launch.at > root.launchTimeout) changed = true
      else next[key] = launch
    }
    if (changed) root.launches = next
  }

  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.launches).length > 0
    onTriggered: root.settleLaunches()
  }

  Connections {
    target: root.shell ? root.shell.bar : null
    ignoreUnknownSignals: true
    function onActivePopoutChanged() {
      if (root.shell.bar.activePopout && Object.keys(root.launches).length > 0) root.launches = ({})
    }
  }

  function entryFor(item) {
    return item ? DesktopEntries.byId(item.key) : null
  }

  function iconFor(item) {
    var entry = entryFor(item)
    var candidates = DockModel.iconCandidates(entry ? entry.icon : "", item ? item.key : "")
    if (root.appLibrary) return root.appLibrary.iconSource(candidates)
    for (var i = 0; i < candidates.length; i++) {
      var themed = Quickshell.iconPath(candidates[i], true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function launch(item) {
    var entry = entryFor(item)
    if (!entry) return
    var next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows.length }
    root.launches = next
    root.launchEntry(entry)
  }

  function launchEntry(entry) {
    if (entry && root.appLibrary) root.appLibrary.launch(entry.id, entry.name)
  }

  function activate(item) {
    if (!item) return
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var mode = (root.appLibrary && typeof root.appLibrary.dockClickMode === "function") ? root.appLibrary.dockClickMode(item.key) : ""
    var index = DockModel.pickClickWindow(mode, item.windows.map(function(window) {
      return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
    }), workspaceId)
    if (index < 0) {
      root.launch(item)
      return
    }
    root.bringForward(item.windows[index])
  }

  property var pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (var i = 0; i < addresses.length; i++)
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })")
  }

  // If the dock is disabled or reloaded within 400ms of restoring a minimized
  // window, flush pending resets immediately so no_anim isn't left stuck on.
  Component.onDestruction: flushNoAnimUnsets()

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  // A window the dock brings forward lands on top of the others, focused; a
  // minimized one first comes back to the workspace in front of the user.
  function bringForward(window) {
    var address = String(window.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    if (!/^0x[0-9a-f]+$/i.test(address)) {
      window.toplevel.activate()
      return
    }
    var target = "window = \"address:" + address + "\""
    if (window.minimized) {
      var monitor = Hyprland.focusedMonitor
      var workspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(workspace >= 1)) return
      // A restored window is simply there again, without animating in.
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspace + "\", " + target + " })")
      scheduleNoAnimUnset(address)
    }
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
  }

  function quit(item) {
    if (!item) return
    var windows = item.windows.slice()
    for (var i = 0; i < windows.length; i++) windows[i].toplevel.close()
  }

  function openApps() {
    appGrid.open()
  }

  readonly property var pinnedKeys: root.pendingPins || DockModel.pinnedIds(root.dockConfig, root.defaultDockConfig)

  function isPinned(key) {
    return root.pinnedKeys.indexOf(key) >= 0
  }

  // Moves an app to a slot in the dock's order, pinning it there; the pins are
  // saved in the new order. The index counts the slots once the app has left
  // its own.
  function placeAt(key, index) {
    if (!key) return
    root.order = DockModel.orderWithKeyAt(root.shownKeys(), key, index)
    var pinned = {}
    root.pinnedKeys.forEach(function(other) { pinned[other] = true })
    pinned[key] = true
    root.savePins(DockModel.pinsInOrder(root.order, pinned, root.pinnedKeys))
  }

  // A reorder shows at once; the saved config catches up after.
  function savePins(pins) {
    root.pendingPins = pins
    Util.execDetached("omarchy-dock pinned " + pins.map(function(id) { return Util.shellQuote(id) }).join(" "))
  }

  function moveItem(fromIndex, toIndex) {
    if (fromIndex !== toIndex) root.placeAt(root.shownKeys()[fromIndex], toIndex)
  }

  // An app dropped before the slot at index, counted as the slots stand.
  function pinAt(key, index) {
    var from = root.shownKeys().indexOf(key)
    root.placeAt(key, from >= 0 && from < index ? index - 1 : index)
  }

  // Keeping an app in the dock puts it at the end; taking one out leaves it in
  // its slot while it still runs.
  function setPinned(key, pinned) {
    if (!key) return
    if (pinned) {
      root.placeAt(key, root.shownKeys().length)
    } else {
      root.pendingPins = root.pinnedKeys.filter(function(other) { return other !== key })
      Util.execDetached("omarchy-dock unpin " + Util.shellQuote(key))
    }
  }

  // Each workspace's layout is read once and cached. It only changes through
  // the layout commands, which ask the dock to refresh, or a config reload.
  // A refresh reads every layout again but keeps the old ones until the new
  // ones arrive: a theme switch reloads the config, and clearing them would
  // hide the dock in the middle of the switch.
  property var modes: ({})
  property var readModes: ({})
  property var pendingModes: []
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function isFloating(workspaceId) {
    return root.modes[workspaceId] === "floating"
  }

  function readMode(workspaceId) {
    if (!(workspaceId >= 1) || root.readModes[workspaceId]) return
    root.readModes[workspaceId] = true
    root.pendingModes.push(workspaceId)
    root.readNextMode()
  }

  function readNextMode() {
    if (modeProc.running || root.pendingModes.length === 0) return
    root.modeProcWorkspace = root.pendingModes.shift()
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(root.modeProcWorkspace)]
    modeProc.running = true
  }

  function refresh() {
    root.readModes = ({})
    root.pendingModes = []
    root.modeGeneration++
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) {
      if (monitors[i].activeWorkspace) root.readMode(monitors[i].activeWorkspace.id)
    }
    // Read the rest ahead of time, so the dock shows or hides the moment the
    // user switches to one.
    var workspaces = Hyprland.workspaces.values
    for (var j = 0; j < workspaces.length; j++) root.readMode(workspaces[j].id)
  }

  Component.onCompleted: {
    refresh()
    syncItemModel()
    recomputeFit()
    Util.execDetached("omarchy-dock sync-glass")
  }
  onWidthChanged: recomputeFit()
  // win11: flipping bottom<->right re-runs the fit in the new axis.
  onPositionChanged: recomputeFit()
  onVerticalChanged: recomputeFit()

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (root.modeProcGeneration !== root.modeGeneration) return
        // A failed read is tried again the next time it is asked for.
        if (!mode) {
          delete root.readModes[root.modeProcWorkspace]
          return
        }
        var next = Object.assign({}, root.modes)
        next[root.modeProcWorkspace] = mode
        root.modes = next
      }
    }
    // Deferred: the process still reports running while it signals exit.
    onExited: Qt.callLater(root.readNextMode)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") root.refresh()
      // Hyprland's window and workspace lists do not follow fullscreen on
      // their own.
      else if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      }
    }
  }

  ShellIpc {
    target: "omarchy.dock"

    // The layout commands call this after changing a workspace's mode.
    function refresh(): void { root.refresh() }
    function apps(): void { appGrid.toggle() }
  }

  // An app dragged out of the app grid: the grid holds the pointer and
  // reports where it is, and the dock on that screen shows where it would land.
  function dockOn(screen) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) return windows[i]
    }
    return null
  }

  function moveExternalDrag(screen, x, y) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) windows[i].moveExternalDrag(x, y)
      else windows[i].endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key) {
    var target = root.dockOn(screen)
    if (target) target.dropExternalDrag(x, y, key)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) windows[i].endExternalDrag()
  }

  Variants {
    id: docks
    model: Quickshell.screens

    delegate: Component {
      DockWindow {
        required property var modelData

        screen: modelData
        dock: root
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      DockMovePreview {
        required property var modelData

        screen: modelData
        showOn: modelData
        dock: root
      }
    }
  }

  // One live watcher per screen: created and destroyed with the
  // screen by Variants, so hotplug needs no bookkeeping here.
  Variants {
    model: Quickshell.screens

    delegate: Component {
      TrayWidthWatcher {
        required property var modelData

        screenName: modelData ? root.trayFileNameFor(modelData.name) : ""
        dock: root
        Component.onDestruction: root.forgetTrayWidth(modelData ? modelData.name : "")
      }
    }
  }

  AppGrid {
    id: appGrid
    appLibrary: root.appLibrary
    dock: root
  }
}
