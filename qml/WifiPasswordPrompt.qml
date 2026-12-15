import QtQuick
import PillBackend

// Password card that grows under a network row (see WifiPanel.qml)
// Same pill field + round arrow button as the lockscreen password box.
// An 802.1X network gets a user name pill above the password pill, and a
// line under it that opens the method, inner method and anonymous identity.
Item {
  id: prompt

  property bool shown: false
  property string ssid: ""
  property bool needsIdentity: false   // 802.1X (PEAP) login
  property color accent: Theme.netConnected   // kept for the host, field uses the neutral hi colour

  signal opened()                    // first grow animation finished
  signal resized()                   // a later grow, e.g. the 802.1X options opened
  signal submitted(string password, string identity, var enterprise)
  signal cancelled()
  signal edited(string text)         // lets the panel keep a draft
  signal identityEdited(string text)
  signal optionsEdited(var options)  // lets the panel keep the 802.1X options draft

  property bool reveal: false
  property bool openedOnce: false
  readonly property real pillHeight: 44
  readonly property real pillGap: 6
  // 802.1X options; PEAP with MSCHAPv2 is what most school and company networks use
  property string eapMethod: "peap"
  property string innerMethod: "mschapv2"
  property bool showOptions: false
  readonly property var innerChoices: eapMethod === "ttls" ? ["pap", "mschapv2", "gtc"] : ["mschapv2", "gtc"]
  readonly property real optionsLineHeight: 22
  readonly property real chipRowHeight: 26
  readonly property real fullHeight: !needsIdentity ? pillHeight
      : pillHeight * 2 + pillGap + optionsLineHeight
        + (showOptions ? (chipRowHeight + pillGap) * 2 + pillHeight + pillGap : 0)

  function methodLabel(m) {
    return { peap: "PEAP", ttls: "TTLS", mschapv2: "MSCHAPv2", gtc: "GTC", pap: "PAP" }[m] || m
  }
  function setEapMethod(m) {
    eapMethod = m
    if (innerChoices.indexOf(innerMethod) < 0) innerMethod = "mschapv2"
  }
  function options() {
    return { eap: eapMethod, phase2: innerMethod, anonymousIdentity: anonField.text, showOptions: showOptions }
  }
  property bool restoring: false
  function setOptions(o) {
    if (!o || o.eap === undefined) return
    restoring = true
    eapMethod = o.eap; innerMethod = o.phase2; anonField.text = o.anonymousIdentity; showOptions = o.showOptions
    restoring = false
  }
  function noteOptions() { if (shown && !restoring) optionsEdited(options()) }
  onEapMethodChanged: noteOptions()
  onInnerMethodChanged: noteOptions()
  onShowOptionsChanged: noteOptions()
  readonly property bool ready: field.text.length > 0 && (!needsIdentity || userField.text.trim().length > 0)

  readonly property color fieldFill: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.10)
  readonly property color fieldEdge: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)

  function focusField() {
    Qt.callLater(() => (needsIdentity && userField.text.length === 0 ? userField : field).forceActiveFocus())
  }
  function setText(t) { field.text = t }
  function setIdentity(t) { userField.text = t }
  function submit() {
    if (needsIdentity && userField.text.trim().length === 0) { userField.forceActiveFocus(); return }
    if (field.text.length === 0) { field.forceActiveFocus(); return }
    prompt.submitted(field.text, needsIdentity ? userField.text.trim() : "",
                     needsIdentity ? { eap: eapMethod, phase2: innerMethod, anonymousIdentity: anonField.text.trim() } : {})
  }

  height: shown ? fullHeight : 0
  visible: height > 0
  clip: true

  Behavior on height {
    NumberAnimation {
      duration: 200
      easing.type: Easing.OutExpo
      onRunningChanged: {
        if (running || !prompt.shown) return
        if (prompt.openedOnce) { prompt.resized(); return }
        prompt.openedOnce = true
        prompt.opened()
      }
    }
  }

  onShownChanged: if (!shown) {
    field.text = ""; userField.text = ""; anonField.text = ""; reveal = false
    eapMethod = "peap"; innerMethod = "mschapv2"; showOptions = false; openedOnce = false
  }

  // user name pill, 802.1X only
  Rectangle {
    id: userPill
    visible: prompt.needsIdentity
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: prompt.pillHeight
    radius: height / 2
    color: prompt.fieldFill
    border.width: 1
    border.color: userField.activeFocus ? Theme.fg3 : prompt.fieldEdge
    Behavior on border.color { ColorAnimation { duration: 160 } }

    Text {
      id: userIcon
      anchors.left: parent.left
      anchors.leftMargin: 18
      anchors.verticalCenter: parent.verticalCenter
      text: "\uf007" // nf-fa-user
      color: userField.activeFocus ? Theme.fg3 : Theme.fg5
      renderType: Text.NativeRendering
      font { family: Theme.nerdFontFamily; pixelSize: 12 }
      Behavior on color { ColorAnimation { duration: 120 } }
    }

    Text {
      anchors.left: userIcon.right
      anchors.leftMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      visible: userField.text.length === 0
      text: "user name"
      color: Theme.fg4
      renderType: Text.NativeRendering
      font { family: Theme.fontFamily; pixelSize: 12 }
    }

    TextInput {
      id: userField
      anchors.left: userIcon.right
      anchors.leftMargin: 10
      anchors.right: parent.right
      anchors.rightMargin: 18
      anchors.verticalCenter: parent.verticalCenter
      clip: true
      color: Theme.fg
      selectByMouse: true
      inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
      renderType: Text.NativeRendering
      font { family: Theme.fontFamily; pixelSize: 12 }
      KeyNavigation.tab: field
      onTextEdited: prompt.identityEdited(text)
      Keys.onReturnPressed: field.forceActiveFocus()
      Keys.onEnterPressed: field.forceActiveFocus()
      Keys.onEscapePressed: prompt.cancelled()
    }
  }

  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    y: prompt.needsIdentity ? prompt.pillHeight + prompt.pillGap : 0
    height: prompt.pillHeight
    radius: height / 2
    color: prompt.fieldFill
    border.width: 1
    border.color: field.activeFocus ? Theme.fg3 : prompt.fieldEdge
    Behavior on border.color { ColorAnimation { duration: 160 } }

    Text {
      id: keyIcon
      anchors.left: parent.left
      anchors.leftMargin: 18
      anchors.verticalCenter: parent.verticalCenter
      text: "\uf084" // nf-fa-key
      color: field.activeFocus ? Theme.fg3 : Theme.fg5
      renderType: Text.NativeRendering
      font { family: Theme.nerdFontFamily; pixelSize: 12 }
      Behavior on color { ColorAnimation { duration: 120 } }
    }

    Text {
      anchors.left: keyIcon.right
      anchors.leftMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      visible: field.text.length === 0
      text: "password"
      color: Theme.fg4
      renderType: Text.NativeRendering
      font { family: Theme.fontFamily; pixelSize: 12 }
    }

    TextInput {
      id: field
      anchors.left: keyIcon.right
      anchors.leftMargin: 10
      anchors.right: eye.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      clip: true
      color: Theme.fg
      selectByMouse: true
      echoMode: prompt.reveal ? TextInput.Normal : TextInput.Password
      passwordCharacter: "•"
      renderType: Text.NativeRendering
      font { family: Theme.fontFamily; pixelSize: 12 }
      KeyNavigation.backtab: prompt.needsIdentity ? userField : null
      KeyNavigation.tab: prompt.needsIdentity ? optionsLine : null
      onTextEdited: prompt.edited(text)
      Keys.onReturnPressed: prompt.submit()
      Keys.onEnterPressed: prompt.submit()
      Keys.onEscapePressed: prompt.cancelled()
    }

    Text {
      id: eye
      anchors.right: joinBtn.left
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      text: prompt.reveal ? "\uf070" : "\uf06e" // eye-slash / eye
      color: eyeMouse.containsMouse ? Theme.fg : Theme.fg5
      renderType: Text.NativeRendering
      font { family: Theme.nerdFontFamily; pixelSize: 12 }
      Behavior on color { ColorAnimation { duration: 120 } }

      MouseArea {
        id: eyeMouse
        anchors.fill: parent
        anchors.margins: -7
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: prompt.reveal = !prompt.reveal
      }
    }

    // round arrow, same as the lockscreen go button
    Rectangle {
      id: joinBtn
      anchors.right: parent.right
      anchors.rightMargin: 7
      anchors.verticalCenter: parent.verticalCenter
      width: 30; height: 30; radius: 15
      color: Theme.fg3
      opacity: prompt.ready ? 1 : 0
      scale: joinMouse.pressed ? 0.9 : (prompt.ready ? 1 : 0.6)
      Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

      Text {
        anchors.centerIn: parent
        text: "\uf061" // nf-fa-arrow_right
        color: Theme.bg
        renderType: Text.NativeRendering
        font { family: Theme.nerdFontFamily; pixelSize: 14 }
      }

      MouseArea {
        id: joinMouse
        anchors.fill: parent
        enabled: prompt.ready
        cursorShape: Qt.PointingHandCursor
        onClicked: prompt.submit()
      }
    }
  }

  // 802.1X: "PEAP · MSCHAPv2" line that opens the options
  // Tab reaches it from the password; Return or Space opens the options
  Item {
    id: optionsLine
    visible: prompt.needsIdentity
    activeFocusOnTab: prompt.needsIdentity
    Keys.onReturnPressed: prompt.showOptions = !prompt.showOptions
    Keys.onEnterPressed: prompt.showOptions = !prompt.showOptions
    Keys.onSpacePressed: prompt.showOptions = !prompt.showOptions
    Keys.onEscapePressed: prompt.cancelled()
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: 18
    y: prompt.pillHeight * 2 + prompt.pillGap
    height: prompt.optionsLineHeight

    Text {
      id: optionsText
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: prompt.methodLabel(prompt.eapMethod) + " \u00b7 " + prompt.methodLabel(prompt.innerMethod)
            + (anonField.text.trim().length > 0 ? " \u00b7 " + anonField.text.trim() : "")
            + "  " + (prompt.showOptions ? "\uf077" : "\uf078") // chevron up / down
      color: optionsMouse.containsMouse || optionsLine.activeFocus ? Theme.fg : Theme.fg4
      renderType: Text.NativeRendering
      font { family: Theme.fontFamily; pixelSize: 10 }
      Behavior on color { ColorAnimation { duration: 120 } }

      MouseArea {
        id: optionsMouse
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: prompt.showOptions = !prompt.showOptions
      }
    }
  }

  component Chip: Rectangle {
    id: chip
    property string label: ""
    property bool selected: false
    signal picked()
    activeFocusOnTab: true
    Keys.onReturnPressed: picked()
    Keys.onEnterPressed: picked()
    Keys.onSpacePressed: picked()
    Keys.onEscapePressed: prompt.cancelled()
    width: chipText.implicitWidth + 22
    height: prompt.chipRowHeight
    radius: height / 2
    color: selected ? Theme.fg3 : prompt.fieldFill
    border.width: 1
    border.color: activeFocus ? Theme.fg : (selected ? Theme.fg3 : prompt.fieldEdge)
    Behavior on color { ColorAnimation { duration: 140 } }

    Text {
      id: chipText
      anchors.centerIn: parent
      text: chip.label
      color: chip.selected ? Theme.bg : Theme.fg4
      renderType: Text.NativeRendering
      font { family: Theme.fontFamily; pixelSize: 10 }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.picked()
    }
  }

  Column {
    id: optionsBox
    visible: prompt.needsIdentity && prompt.showOptions
    anchors.left: parent.left
    anchors.right: parent.right
    y: optionsLine.y + optionsLine.height + prompt.pillGap
    spacing: prompt.pillGap

    Row {
      spacing: 6
      Repeater {
        model: ["peap", "ttls"]
        Chip {
          required property string modelData
          label: prompt.methodLabel(modelData)
          selected: prompt.eapMethod === modelData
          onPicked: prompt.setEapMethod(modelData)
        }
      }
    }

    Row {
      spacing: 6
      Repeater {
        model: prompt.innerChoices
        Chip {
          required property string modelData
          label: prompt.methodLabel(modelData)
          selected: prompt.innerMethod === modelData
          onPicked: prompt.innerMethod = modelData
        }
      }
    }

    // anonymous identity: the outer identity sent before the tunnel; empty sends the user name
    Rectangle {
      width: parent.width
      height: prompt.pillHeight
      radius: height / 2
      color: prompt.fieldFill
      border.width: 1
      border.color: anonField.activeFocus ? Theme.fg3 : prompt.fieldEdge
      Behavior on border.color { ColorAnimation { duration: 160 } }

      Text {
        id: anonIcon
        anchors.left: parent.left
        anchors.leftMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        text: "\uf2bd" // nf-fa-user_circle
        color: anonField.activeFocus ? Theme.fg3 : Theme.fg5
        renderType: Text.NativeRendering
        font { family: Theme.nerdFontFamily; pixelSize: 12 }
      }

      Text {
        anchors.left: anonIcon.right
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: anonField.text.length === 0
        text: "anonymous identity (optional)"
        color: Theme.fg4
        renderType: Text.NativeRendering
        font { family: Theme.fontFamily; pixelSize: 12 }
      }

      TextInput {
        id: anonField
        activeFocusOnTab: true
        anchors.left: anonIcon.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        color: Theme.fg
        selectByMouse: true
        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        renderType: Text.NativeRendering
        font { family: Theme.fontFamily; pixelSize: 12 }
        Keys.onReturnPressed: prompt.submit()
        Keys.onEnterPressed: prompt.submit()
        Keys.onEscapePressed: prompt.cancelled()
        onTextEdited: prompt.noteOptions()
      }
    }
  }
}
