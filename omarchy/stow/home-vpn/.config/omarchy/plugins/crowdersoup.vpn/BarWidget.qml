import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Left click turns the home VPN on or off. Right click turns it on for all
// traffic. The icon follows NetworkManager, so nmcli in a terminal shows too.
BarWidget {
  id: root
  moduleName: "crowdersoup.vpn"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property string mode: "off" // off, home, home-full
  property bool busy: false
  readonly property bool on: mode !== "off"
  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("vpn.sh")).replace(/^file:\/\//, ""))

  function change(args) {
    if (busy) return
    busy = true
    action.command = [script].concat(args)
    action.running = true
  }

  function refresh() {
    if (!status.running) status.running = true
  }

  function finish(result) {
    busy = false
    if (result === "at-home" || result === "no-answer" || result === "failed" || result === "") {
      Quickshell.execDetached(["omarchy-notification-send", "-g", "󰦜",
        strings.t("notify.title"), strings.t("notify." + (result || "failed"))])
    }
    refresh()
  }

  Component.onCompleted: refresh()

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: action
    stdout: StdioCollector { id: actionOut }
    onExited: root.finish(actionOut.text.trim())
  }

  Process {
    id: status
    command: [root.script, "status"]
    stdout: StdioCollector {
      onStreamFinished: {
        var value = text.trim()
        root.mode = value === "home" || value === "home-full" ? value : "off"
      }
    }
  }

  // Sleeps until NetworkManager reports a change, rather than polling.
  Process {
    id: monitor
    running: true
    command: ["nmcli", "monitor"]
    stdout: SplitParser { onRead: settle.restart() }
    onExited: revive.restart()
  }
  Timer { id: settle; interval: 250; onTriggered: root.refresh() }
  Timer { id: revive; interval: 5000; onTriggered: { monitor.running = true; root.refresh() } }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.busy ? "󱆢" : root.on ? "󰦝" : "󰦜"
    dimmed: root.busy || !root.on
    tooltipText: root.busy ? strings.t("tooltip.busy")
      : root.mode === "home-full" ? strings.t("tooltip.full")
      : root.on ? strings.t("tooltip.home") : strings.t("tooltip.off")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.MiddleButton) return
      if (root.on) root.change(["off"])
      else root.change(["on", mouseButton === Qt.RightButton ? "home-full" : "home"])
    }
  }
}
