import QtQuick
import Quickshell.Io

// The hardware notch of an Apple Silicon panel under Asahi Linux, in logical
// pixels. appledrm reports it per connector in /sys/class/drm/card*-<output>/:
// "notch" is "shown" while the panel includes the notch strip, and
// "cutout_geometry" is "panelW panelH x y w h topRadius bottomRadius stripH"
// in device pixels (MacBook Pro 14 M4 Pro: "3024 1964 1328 0 368 63 0 20 74").
// Read once per screen; a change to the notch setting needs a shell restart.
Item {
  id: root
  visible: false

  // the output name (eDP-1) and the screen's logical width
  property string screenName: ""
  property real logicalWidth: 0

  property bool shown: false
  property var geometry: []

  readonly property real ratio: geometry.length >= 9 && geometry[0] > 0 ? logicalWidth / geometry[0] : 0
  readonly property bool active: shown && ratio > 0 && geometry[4] > 0
  readonly property real cutoutX: active ? geometry[2] * ratio : 0
  readonly property real cutoutWidth: active ? geometry[4] * ratio : 0
  readonly property real stripHeight: active ? geometry[8] * ratio : 0

  function parse(text) {
    const lines = text.trim().split("\n")
    shown = lines.length >= 2 && lines[0].trim() === "shown"
    const fields = lines.length >= 2 ? lines[1].trim().split(/\s+/).map(Number) : []
    geometry = fields.length >= 9 && fields.every(n => Number.isFinite(n) && n >= 0) ? fields : []
  }

  function read() {
    shown = false
    geometry = []
    // an empty name would match every connector (card*-)
    if (screenName === "") return
    reader.running = true
  }

  Process {
    id: reader
    // the name is an argument ($1), never part of the script
    command: ["sh", "-c", "for d in /sys/class/drm/card*-\"$1\"; do cat \"$d/notch\" \"$d/cutout_geometry\"; done 2>/dev/null", "sh", root.screenName]
    stdout: StdioCollector {
      onStreamFinished: root.parse(this.text)
    }
  }

  onScreenNameChanged: read()
  Component.onCompleted: read()
}
