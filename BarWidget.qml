import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "qml/Look.js" as Look

// Settings face for Border FX. The service owns the look in the
// wmfeht.border-fx plugins[] entry; this widget only edits it through the
// same Rust control plane the service uses, so shell.json stays the one
// source of truth.
BarWidget {
  id: root
  moduleName: "wmfeht.border-fx"

  readonly property color settingsInk: root.bar ? root.settingsInk : Commons.Color.foreground
  readonly property string settingsFont: root.bar ? root.settingsFont : Style.font.family
  readonly property string pluginId: "wmfeht.border-fx"
  readonly property var borderService: bar && bar.shell && typeof bar.shell.serviceFor === "function"
    ? bar.shell.serviceFor(root.pluginId) : null
  readonly property var look: root.borderService && root.borderService.look
    ? root.borderService.look : Look.merge({}, null)
  readonly property var entry: root.borderService && root.borderService.entry
    ? root.borderService.entry : ({})
  readonly property string launcherPath: root.borderService && typeof root.borderService.launcher === "function"
    ? root.borderService.launcher() : ""

  // Live slider values while a pointer is down. A release writes the value
  // through the CLI; the service's file watch applies it a moment later.
  property var draft: ({})
  property bool popupOpen: false
  property string inFlightJson: ""
  property string queuedJson: ""

  function current(key) {
    if (Object.prototype.hasOwnProperty.call(root.draft, key))
      return root.draft[key]
    var value = root.look ? root.look[key] : undefined
    return value === undefined ? Look.DEFAULTS[key] : value
  }

  function preview(key, value) {
    var next = {}
    for (var k in root.draft) next[k] = root.draft[k]
    next[key] = value
    root.draft = next
  }

  function clearDraft(key) {
    var next = {}
    for (var k in root.draft) if (k !== key) next[k] = root.draft[k]
    root.draft = next
  }

  readonly property var motionModes: ["none", "orbit", "breathe", "heartbeat", "edge"]

  function motionLabel(mode) {
    return String(mode || "none").toUpperCase()
  }

  function cycleMotion() {
    var i = root.motionModes.indexOf(String(root.current("motion") || "none"))
    if (i < 0) i = 0
    root.commit("motion", root.motionModes[(i + 1) % root.motionModes.length])
  }

  function formatValue(key, value) {
    var n = Number(value)
    if (!isFinite(n)) return String(value)
    var unit = ""
    if (key === "pinDeg" || key === "angleOffset" || key === "shimmerDeg") unit = "°"
    else if (key === "shimmerHz" || key === "pulseHz") unit = " Hz"
    else if (key === "shimmerScaleMin" || key === "shimmerScaleMax") unit = "×"
    if (Look.INT_RANGE[key]) return Math.round(n) + unit
    return n.toFixed(n < 0.1 ? 3 : 2) + unit
  }

  // Build the canonical plugins[] entry: keep everything the user already has,
  // drop keys being reset, remove changed keys from effect overlays so the
  // top-level value wins, then apply the new values.
  function buildEntry(changes, removed) {
    var source = root.entry || {}
    var out = {}
    for (var k in source) {
      if (k === "id" || removed.indexOf(k) !== -1) continue
      out[k] = source[k]
    }
    for (var e in out) {
      var value = out[e]
      if (!value || typeof value !== "object" || Array.isArray(value)) continue
      var nested = {}
      for (var n in value) {
        if (Object.prototype.hasOwnProperty.call(changes, n) || removed.indexOf(n) !== -1) continue
        nested[n] = value[n]
      }
      out[e] = nested
    }
    for (var c in changes) out[c] = changes[c]
    out.id = root.pluginId
    return out
  }

  function queueEntry(entry) {
    if (!root.launcherPath) return
    root.queuedJson = JSON.stringify(entry)
    if (!restoreProc.running) root.startNextRestore()
  }

  function startNextRestore() {
    if (!root.queuedJson) return
    root.inFlightJson = root.queuedJson
    root.queuedJson = ""
    restoreProc.command = ["bash", root.launcherPath, "shell-look", "restore", root.inFlightJson]
    restoreProc.running = true
  }

  function commit(key, value) {
    root.preview(key, value)
    var changes = {}
    changes[key] = value
    root.queueEntry(root.buildEntry(changes, []))
  }

  function reset(key) {
    root.clearDraft(key)
    root.queueEntry(root.buildEntry({}, [key]))
  }

  function close() {
    root.popupOpen = false
    root.draft = ({})
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "FX"
    tooltipText: "Border FX settings"
    onPressed: function(buttonId) {
      if (buttonId === Qt.LeftButton) root.popupOpen = !root.popupOpen
    }
  }

  Process {
    id: restoreProc
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn(root.pluginId + ": settings restore exited " + exitCode)
      root.startNextRestore()
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(330))
    contentHeight: popup.fittedContentHeight(Style.space(430), Style.space(560))

    Flickable {
      id: flick
      anchors.fill: parent
      contentWidth: width
      contentHeight: settingsColumn.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: settingsColumn
        width: flick.width
        spacing: Style.space(9)

        Item {
          width: parent.width
          height: headerText.implicitHeight

          Text {
            id: headerText
            textFormat: Text.PlainText
            text: "BORDER FX"
            color: root.settingsInk
            font.family: root.settingsFont
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.borderService ? "LIVE" : "SERVICE OFFLINE"
            color: root.settingsInk
            opacity: 0.55
            font.family: root.settingsFont
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: "Changes apply when you release a slider. Right-click a slider to reset it."
          color: root.settingsInk
          opacity: 0.65
          wrapMode: Text.WordWrap
          font.family: root.settingsFont
          font.pixelSize: Style.font.caption
        }

        PanelSeparator { foreground: root.settingsInk }

        Item {
          width: parent.width
          height: Math.max(effectLabel.implicitHeight, effectSwitch.implicitHeight)

          Text {
            id: effectLabel
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "RIPPLE EFFECT"
            color: root.settingsInk
            opacity: 0.7
            font.family: root.settingsFont
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          ToggleSwitch {
            id: effectSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: root.current("effect") === "ripple"
            foreground: root.settingsInk
            interactive: false
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.commit("effect", root.current("effect") === "ripple" ? "shiny" : "ripple")
          }
        }

        Button {
          width: parent.width
          text: "MOTION · " + root.motionLabel(root.current("motion"))
          foreground: root.settingsInk
          bordered: true
          onClicked: root.cycleMotion()
        }

        SliderSetting {
          settingKey: "motionHz"
          label: "MOTION RATE"
          visible: root.current("motion") !== "none"
        }

        SliderSetting {
          settingKey: "motionDepth"
          label: "MOTION DEPTH"
          visible: root.current("motion") !== "none"
        }

        SliderSetting { settingKey: "borderSize"; label: "BORDER SIZE" }

        ToggleSetting { settingKey: "activeOnly"; label: "ACTIVE WINDOW ONLY" }
        ToggleSetting { settingKey: "pulse"; label: "PULSE" }
        SliderSetting { settingKey: "pulseHz"; label: "PULSE RATE" }

        Column {
          width: parent.width
          spacing: Style.space(8)
          visible: root.current("effect") === "shiny"

          SectionLabel { text: "SHINY" }

          SliderSetting { settingKey: "pinDeg"; label: "LIGHT DIRECTION" }
          SliderSetting { settingKey: "angleOffset"; label: "ANGLE OFFSET" }
          SliderSetting { settingKey: "lobe"; label: "LIGHT LOBE" }
          ToggleSetting { settingKey: "shimmer"; label: "SHIMMER" }
          SliderSetting { settingKey: "shimmerHz"; label: "SHIMMER RATE" }
          SliderSetting { settingKey: "shimmerDeg"; label: "SHIMMER WANDER" }
          SliderSetting { settingKey: "shimmerScaleMin"; label: "SHIMMER SCALE MIN" }
          SliderSetting { settingKey: "shimmerScaleMax"; label: "SHIMMER SCALE MAX" }
          ToggleSetting { settingKey: "mirror"; label: "MIRROR LIGHT" }
          ToggleSetting { settingKey: "specularHalo"; label: "SPECULAR HALO" }
        }

        Column {
          width: parent.width
          spacing: Style.space(8)
          visible: root.current("effect") === "ripple"

          SectionLabel { text: "RIPPLE" }

          SliderSetting { settingKey: "rippleFreq"; label: "RIPPLE FREQUENCY" }
          SliderSetting { settingKey: "rippleSpeed"; label: "RIPPLE SPEED" }
          SliderSetting { settingKey: "rippleGain"; label: "RIPPLE GAIN" }
          SliderSetting { settingKey: "ripplePower"; label: "RIPPLE POWER" }
          SliderSetting { settingKey: "rippleOriginX"; label: "ORIGIN X" }
          SliderSetting { settingKey: "rippleOriginY"; label: "ORIGIN Y" }
          SliderSetting { settingKey: "rippleFade"; label: "RIPPLE FADE" }
        }
      }
    }
  }

  component SectionLabel: Text {
    width: parent ? parent.width : implicitWidth
    textFormat: Text.PlainText
    color: root.settingsInk
    opacity: 0.5
    font.family: root.settingsFont
    font.pixelSize: Style.font.caption
    font.bold: true
  }

  component SliderSetting: Column {
    id: row
    property string settingKey: ""
    property string label: ""
    readonly property var range: Look.INT_RANGE[row.settingKey]
      || Look.FLOAT_RANGE[row.settingKey] || ({ min: 0, max: 1 })
    readonly property bool isInteger: Look.INT_RANGE[row.settingKey] !== undefined

    width: parent ? parent.width : 0
    spacing: Style.space(4)

    Item {
      width: parent.width
      height: Math.max(rowLabel.implicitHeight, rowValue.implicitHeight)

      Text {
        id: rowLabel
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: row.label
        color: root.settingsInk
        opacity: 0.7
        font.family: root.settingsFont
        font.pixelSize: Style.font.caption
        font.bold: true
      }

      Text {
        id: rowValue
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.formatValue(row.settingKey, slider.dragging ? slider.liveValue : root.current(row.settingKey))
        color: root.settingsInk
        opacity: 0.75
        font.family: root.settingsFont
        font.pixelSize: Style.font.caption
      }
    }

    PanelSlider {
      id: slider
      width: parent.width
      bar: root.bar
      minimum: row.range.min
      maximum: row.range.max
      step: row.isInteger ? 1 : Math.max(0.001, (row.range.max - row.range.min) / 100)
      integer: row.isInteger
      value: root.current(row.settingKey)
      onMoved: function(value) { root.preview(row.settingKey, value) }
      onReleased: function(value) { root.commit(row.settingKey, value) }
      onRightClicked: root.reset(row.settingKey)
    }
  }

  component ToggleSetting: Item {
    id: toggleRow
    property string settingKey: ""
    property string label: ""

    width: parent ? parent.width : 0
    height: Math.max(toggleLabel.implicitHeight, toggleSwitch.implicitHeight)

    Text {
      id: toggleLabel
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: toggleRow.label
      color: root.settingsInk
      opacity: 0.7
      font.family: root.settingsFont
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    ToggleSwitch {
      id: toggleSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: !!root.current(toggleRow.settingKey)
      foreground: root.settingsInk
      interactive: false
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: root.commit(toggleRow.settingKey, !root.current(toggleRow.settingKey))
    }
  }
}
