import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Remote control for an LG webOS TV. Click the bar icon (or bind
// `omarchy-shell shell toggle daankrol.lgremote` to a key) for a panel with
// power, a D-pad, playback, volume, app shortcuts and inputs. The keyboard
// drives the TV while the panel is open: arrows, Enter = OK,
// Backspace = back, H = home, +/- volume, M mute, T to type on the TV.
//
// bin/tvctl does the talking over the TV's local websocket. `tvctl serve`
// runs only while the panel is open (and for a minute after, so reopening is
// instant); nothing polls or connects while the panel is closed.
Panel {
  id: root
  moduleName: "daankrol.lgremote"
  ipcTarget: "daankrol.lgremote"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string ctl: {
    var url = String(Qt.resolvedUrl("bin/tvctl"))
    if (url.indexOf("file://") === 0) url = url.slice(7)
    try { url = decodeURIComponent(url) } catch (e) {}
    return url
  }

  property var tv: Model.empty()
  property bool lingering: false
  // Pairing from the panel: "" when idle, else searching / connecting /
  // prompt / paired / error (from `tvctl pair --progress`).
  property string pairStep: ""
  property string pairReason: ""

  readonly property bool isOn: tv.state === "on"
  readonly property bool isOff: tv.state === "off" || tv.state === "standby"
  readonly property bool busy: tv.state === "connecting" || tv.state === "waking" || tv.state === "unknown"
  readonly property string onScreen: Model.appTitle(tv)
  readonly property var shortcuts: Model.shortcuts(tv.apps, 9)

  onOpenedChanged: {
    if (opened) { lingerTimer.stop(); lingering = true; if (serveProc.running) send("refresh") }
    else lingerTimer.restart()
  }

  function send(cmd) {
    if (serveProc.running) serveProc.write(cmd + "\n")
    if (root.opened && !field.activeFocus) keys.forceActiveFocus()
  }

  function setVolume(v) {
    var next = Object.assign({}, root.tv)
    next.volume = Math.round(v)
    root.tv = next
    send("volume " + Math.round(v))
  }

  function pair() {
    if (pairProc.running) return
    root.pairStep = "searching"
    root.pairReason = ""
    pairProc.running = true
  }

  function pairText() {
    switch (root.pairStep) {
    case "searching": return strings.t("pair.searching")
    case "connecting": return strings.t("pair.connecting")
    case "prompt": return strings.t("pair.prompt")
    case "paired": return strings.t("pair.paired")
    case "error": return root.pairReason === "notfound" ? strings.t("pair.notfound") : strings.t("pair.failed")
    default: return ""
    }
  }

  function stateText() {
    switch (root.tv.state) {
    case "on": return root.onScreen !== "" ? strings.t("state.onWith").arg(root.onScreen) : strings.t("state.on")
    case "screenoff": return strings.t("state.screenoff")
    case "waking": return strings.t("state.waking")
    case "off": case "standby": return strings.t("state.off")
    case "unpaired": return strings.t("state.unpaired")
    default: return strings.t("state.connecting")
    }
  }

  // ---- Connection

  Process {
    id: serveProc
    running: root.opened || root.lingering
    stdinEnabled: true
    command: [root.ctl, "serve"]
    stdout: SplitParser {
      onRead: function(line) {
        var next = Model.parseState(line)
        if (next) root.tv = next
      }
    }
    onExited: {
      if (root.opened) restartServe.start()
      else root.tv = Object.assign(Model.empty(), { state: root.isOn ? "on" : root.tv.state })
    }
  }
  Process {
    id: pairProc
    command: [root.ctl, "pair", "--progress"]
    stdout: SplitParser {
      onRead: function(line) {
        var step = Model.parsePairStep(line)
        if (!step) return
        root.pairStep = step.step
        root.pairReason = step.reason
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0 && root.pairStep !== "error") root.pairStep = "error"
      if (root.pairStep === "paired") {
        // Reconnect with the new settings.
        serveProc.running = false
        restartServe.start()
        pairDone.restart()
      }
    }
  }
  Timer { id: pairDone; interval: 4000; onTriggered: root.pairStep = "" }

  Timer { id: restartServe; interval: 2000; onTriggered: if (root.opened) serveProc.running = true }
  Timer { id: lingerTimer; interval: 60000; onTriggered: root.lingering = false }

  // ---- Bar icon

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.isOn ? "\u{F0EC5}" : "\u{F0EC6}"
    dimmed: !root.isOn
    tooltipText: root.opened ? "" : (root.tv.state === "unknown" ? strings.t("tooltip") : root.stateText())
    onPressed: function(b) { root.toggle() }
  }

  // ---- Panel

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keys
    contentWidth: panel.fittedContentWidth(Style.space(300))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    readonly property color fg: Commons.Color.popups.text
    readonly property color dim: Qt.darker(fg, 1.6)
    readonly property real pad: Style.space(58)

    FocusScope {
      id: keys
      width: parent.width
      height: column.implicitHeight
      focus: true

      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) { root.close(); event.accepted = true; return }
        if (event.key === Qt.Key_Tab) { root.switchPanel(1); event.accepted = true; return }
        if (event.key === Qt.Key_Backtab) { root.switchPanel(-1); event.accepted = true; return }
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (event.text === "t" || event.text === "/") { field.forceActiveFocus(); event.accepted = true; return }
        if (event.text === "o" && !root.isOn) { root.send("on"); event.accepted = true; return }
        var cmd = Model.commandForKey(event.key, event.text)
        if (cmd !== "" && root.isOn) { root.send(cmd); event.accepted = true }
      }

      Column {
        id: column
        width: parent.width
        spacing: Style.space(12)

        // ---- Status
        Row {
          width: parent.width
          spacing: Style.space(12)

          Text {
            id: bigIcon
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.isOn ? "\u{F0502}" : "\u{F083B}"
            color: root.isOn ? Commons.Color.accent : panel.dim
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.displayLarge
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)
            width: parent.width - bigIcon.width - powerButton.width - Style.space(24)

            Text {
              textFormat: Text.PlainText
              text: strings.t("title")
              color: panel.fg
              font.family: Style.font.family
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              width: parent.width
              elide: Text.ElideRight
              text: root.stateText()
              color: root.isOn ? Commons.Color.accent : Qt.darker(panel.fg, 1.3)
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          Button {
            id: powerButton
            anchors.verticalCenter: parent.verticalCenter
            bordered: true
            foreground: panel.fg
            iconText: "\u{F0425}"
            text: root.isOn || root.tv.state === "screenoff" ? strings.t("action.off") : strings.t("action.on")
            enabled: root.tv.state !== "unpaired" && root.tv.state !== "waking"
            opacity: enabled ? 1 : 0.5
            onClicked: root.send(root.isOn || root.tv.state === "screenoff" ? "off" : "on")
          }
        }

        Text {
          visible: root.isOff || root.tv.state === "unpaired" || root.tv.state === "screenoff"
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: root.tv.state === "unpaired" ? strings.t("hint.unpaired")
            : root.tv.state === "screenoff" ? strings.t("hint.screenoff")
            : strings.t("hint.off")
          color: panel.dim
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        // Pairing: first run, or the TV moved to another address.
        Row {
          visible: root.tv.state === "unpaired" || root.isOff || root.pairStep !== ""
          width: parent.width
          spacing: Style.space(10)

          Button {
            id: pairButton
            anchors.verticalCenter: parent.verticalCenter
            bordered: true
            foreground: panel.fg
            iconText: "\u{F0349}"
            text: root.tv.state === "unpaired" ? strings.t("action.pair") : strings.t("action.repair")
            enabled: !pairProc.running
            opacity: enabled ? 1 : 0.6
            onClicked: root.pair()
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - pairButton.width - Style.space(10)
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: root.pairText()
            color: root.pairStep === "prompt" || root.pairStep === "paired" ? Commons.Color.accent : panel.dim
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        // ---- Everything below needs the TV on
        Column {
          visible: root.isOn
          width: parent.width
          spacing: Style.space(12)

          // D-pad
          Grid {
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 3
            spacing: Style.space(6)

            Repeater {
              model: [
                ["key MENU", "\u{F0493}", "key.settings"], ["key UP", "\u{F0143}", ""], ["key INFO", "\u{F02FC}", "key.info"],
                ["key LEFT", "\u{F0141}", ""], ["key ENTER", "OK", ""], ["key RIGHT", "\u{F0142}", ""],
                ["key BACK", "\u{F004D}", "key.back"], ["key DOWN", "\u{F0140}", ""], ["key HOME", "\u{F02DC}", "key.home"]
              ]
              delegate: Button {
                required property var modelData
                required property int index
                width: panel.pad
                height: panel.pad
                bordered: index % 2 === 1 || index === 4
                foreground: index % 2 === 1 || index === 4 ? panel.fg : panel.dim
                selected: index === 4
                iconText: modelData[1] !== "OK" ? modelData[1] : ""
                text: modelData[1] === "OK" ? "OK" : ""
                iconSize: Style.font.icon * 1.3
                tooltipText: modelData[2] ? strings.t(modelData[2]) : ""
                onClicked: root.send(modelData[0])
              }
            }
          }

          // Playback
          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.space(6)
            Repeater {
              model: [
                ["key REWIND", "\u{F045F}"], ["key PLAY", "\u{F040A}"], ["key PAUSE", "\u{F03E4}"], ["key FASTFORWARD", "\u{F0211}"]
              ]
              delegate: Button {
                required property var modelData
                width: panel.pad
                foreground: panel.fg
                iconText: modelData[1]
                onClicked: root.send(modelData[0])
              }
            }
          }

          // Volume
          Item {
            width: parent.width
            height: Math.max(muteButton.implicitHeight, volumeSlider.implicitHeight)

            Button {
              id: muteButton
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              foreground: root.tv.muted ? Commons.Color.accent : panel.fg
              iconText: root.tv.muted ? "\u{F0581}" : "\u{F057E}"
              tooltipText: strings.t("action.mute")
              onClicked: root.send("mute")
            }
            Button {
              id: volumeDownButton
              anchors.left: muteButton.right
              anchors.leftMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              foreground: panel.dim
              iconText: "\u{F0374}"
              iconSize: Style.font.icon * 0.8
              tooltipText: strings.t("action.volumeDown")
              enabled: root.tv.volume > 0
              onClicked: root.send("volume down")
            }
            PanelSlider {
              id: volumeSlider
              bar: root.bar
              anchors.left: volumeDownButton.right
              anchors.right: volumeUpButton.left
              anchors.leftMargin: Style.space(4)
              anchors.rightMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              minimum: 0
              maximum: 100
              step: 1
              integer: true
              enabled: root.tv.volume >= 0
              value: Math.max(0, root.tv.volume)
              onReleased: function(v) { root.setVolume(v) }
            }
            Button {
              id: volumeUpButton
              anchors.right: volumeText.left
              anchors.rightMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              foreground: panel.dim
              iconText: "\u{F0415}"
              iconSize: Style.font.icon * 0.8
              tooltipText: strings.t("action.volumeUp")
              enabled: root.tv.volume >= 0 && root.tv.volume < 100
              onClicked: root.send("volume up")
            }
            Text {
              id: volumeText
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(28)
              horizontalAlignment: Text.AlignRight
              textFormat: Text.PlainText
              text: root.tv.volume >= 0 ? Commons.I18n.formatNumber(root.tv.volume) : "–"
              color: panel.fg
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          // Apps
          PanelSectionHeader {
            visible: root.shortcuts.length > 0
            width: parent.width
            text: strings.t("section.apps")
            foreground: panel.fg
          }
          Flow {
            visible: root.shortcuts.length > 0
            width: parent.width
            spacing: Style.space(6)
            Repeater {
              model: root.shortcuts
              delegate: Button {
                required property var modelData
                bordered: true
                selected: modelData.id === root.tv.app
                foreground: panel.fg
                text: modelData.title
                fontSize: Style.font.bodySmall
                onClicked: root.send("launch " + modelData.id)
              }
            }
          }

          // Inputs
          PanelSectionHeader {
            visible: root.tv.inputs.length > 0
            width: parent.width
            text: strings.t("section.inputs")
            foreground: panel.fg
          }
          Flow {
            visible: root.tv.inputs.length > 0
            width: parent.width
            spacing: Style.space(6)
            Repeater {
              model: root.tv.inputs
              delegate: Button {
                required property var modelData
                bordered: true
                selected: modelData.appId !== "" && modelData.appId === root.tv.app
                foreground: modelData.connected ? panel.fg : panel.dim
                iconText: "\u{F0841}"
                text: modelData.label
                fontSize: Style.font.bodySmall
                onClicked: root.send("input " + modelData.id)
              }
            }
          }

          // Type on the TV
          TextField {
            id: field
            width: parent.width
            foreground: panel.fg
            placeholderText: strings.t("placeholder.type")
            Keys.onEscapePressed: { text = ""; keys.forceActiveFocus() }
            Keys.onTabPressed: function(event) { keys.forceActiveFocus(); event.accepted = true }
            onAccepted: {
              var t = text.replace(/[\r\n]/g, " ")
              if (t !== "") root.send("type " + t)
              else root.send("enter")
              text = ""
              keys.forceActiveFocus()
            }
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: strings.t("hint.keys")
            color: panel.dim
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        Text {
          visible: root.tv.error !== "" && root.isOn
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: root.tv.error
          color: Commons.Color.urgent || panel.dim
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
