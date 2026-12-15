import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// Watches the tray clone's per-screen width file and feeds Dock.qml.
// Published by win11.tray: ~/.local/state/omarchy/traywidth/<screen>.txt
// Written atomically (FileView atomicWrites) once per reveal frame, so a
// reload can never see a half-written value. One watcher per screen,
// created by Dock.qml's Variants delegate — see Dock.qml.
Item {
  id: watcher
  property string screenName: ""
  property var dock: null

  FileView {
    id: watcherFile
    path: ""
    watchChanges: true
    printErrors: false
    onLoaded: watcher.apply(text())
    onFileChanged: reload()
  }

  Component.onCompleted: watcherFile.path = Quickshell.env("HOME") + "/.local/state/omarchy/traywidth/" + watcher.screenName + ".txt"

  function apply(raw) {
    var v = parseFloat(String(raw || "").trim())
    if (isFinite(v) && dock && typeof dock.setTrayWidth === "function")
      dock.setTrayWidth(screenName, v)
  }
}
