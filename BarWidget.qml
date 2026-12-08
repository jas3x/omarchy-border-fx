import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "qml/Look.js" as Look
import "qml/ColorThemes.js" as ColorThemes

// Settings face for Border FX. The service owns the look in the
// wmfeht.border-fx plugins[] entry; this widget only edits it through the
// same Rust control plane the service uses, so shell.json stays the one
// source of truth.
BarWidget {
  id: root
  moduleName: "wmfeht.border-fx"

  readonly property color settingsInk: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string settingsFont: root.bar ? root.bar.fontFamily : Style.font.family
  readonly property string pluginId: "wmfeht.border-fx"
  readonly property var borderService: bar && bar.shell && typeof bar.shell.serviceFor === "function"
    ? bar.shell.serviceFor(root.pluginId) : null
  readonly property var look: root.borderService && root.borderService.look
    ? root.borderService.look : Look.merge({}, null)
  readonly property var entry: root.borderService && root.borderService.entry
    ? root.borderService.entry : ({})
  readonly property string launcherPath: root.borderService && typeof root.borderService.launcher === "function"
    ? root.borderService.launcher() : ""

  // Live values while a pointer is down. A release writes the value through
  // the CLI; the service's file watch applies it a moment later.
  property var draft: ({})
  property bool popupOpen: false
  property string inFlightJson: ""
  property string queuedJson: ""
  property string expandedKey: ""
  property var colorEdit: null
  property string colorTheme: "custom"
  readonly property bool colorThemeLocked: root.colorTheme !== "custom"

  readonly property var motionEffects: [
    { mode: "orbit", label: "ORBIT", desc: "The highlight sweeps around the ring while its lit band gently widens and narrows." },
    { mode: "breathe", label: "BREATHE", desc: "A slow swell of ring thickness and lit-band width, then a slow settle." },
    { mode: "heartbeat", label: "HEARTBEAT", desc: "A sharp double thump in thickness, followed by a rest." },
    { mode: "edge", label: "EDGE", desc: "Experimental: a halo pushes outward past the border instead of staying on it." },
    { mode: "march", label: "MARCH", desc: "A dashed pattern crawls around the perimeter." },
    { mode: "flare", label: "FOCUS FLARE", desc: "Windows only: a sharp flare when a window gains focus, then a quick decay." }
  ]

  readonly property var motionDefaults: ({
    orbit: { hz: 0.25, depth: 0.5 },
    breathe: { hz: 0.15, depth: 0.45 },
    heartbeat: { hz: 0.6, depth: 0.6 },
    edge: { hz: 0.2, depth: 0.5 },
    march: { hz: 0.8, depth: 0.7 },
    flare: { hz: 0.8, depth: 0.7 }
  })

  readonly property var colorTargets: [
    { key: "colA", label: "HIGHLIGHT" },
    { key: "colB", label: "SHOULDER" },
    { key: "baseColor", label: "WRAP" }
  ]

  // colA/colB are the fallback comet when the ramp has fewer than two
  // colors. With a multi-stop ramp they are ignored by the shader, so do
  // not offer edits that cannot show up.
  readonly property var visibleColorTargets: {
    var out = []
    for (var i = 0; i < root.colorTargets.length; i++) {
      var target = root.colorTargets[i]
      if (target.key === "baseColor" || root.gradientColors.length < 2)
        out.push(target)
    }
    return out
  }

  onPopupOpenChanged: {
    if (root.popupOpen && !root.colorEdit && root.gradientColors.length > 0)
      root.editGradientColor(0)
  }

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

  function formatValue(key, value) {
    var n = Number(value)
    if (!isFinite(n)) return String(value)
    var unit = ""
    if (key === "pinDeg" || key === "angleOffset" || key === "shimmerDeg") unit = "°"
    else if (key === "shimmerHz" || key === "pulseHz" || key === "motionHz") unit = " Hz"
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

  function isColorKey(key) {
    return ["gradient", "gradientCw", "gradientPositions", "gradientPositionsCw", "colA", "colB", "baseColor"].indexOf(key) !== -1
  }

  function commit(key, value) {
    var changes = {}
    changes[key] = value
    if (root.isColorKey(key)) {
      changes.colorTheme = "custom"
      root.colorTheme = "custom"
    }
    root.previewMany(changes)
    root.queueEntry(root.buildEntry(changes, []))
  }

  function reset(key) {
    root.clearDraft(key)
    root.queueEntry(root.buildEntry({}, [key]))
  }

  function resetKeys(keys) {
    var changes = {}
    for (var i = 0; i < keys.length; i++) {
      root.clearDraft(keys[i])
      if (root.isColorKey(keys[i])) {
        changes.colorTheme = "custom"
        root.colorTheme = "custom"
      }
    }
    root.queueEntry(root.buildEntry(changes, keys))
  }

  function motionDefault(mode) {
    return root.motionDefaults[mode] || ({ hz: 0.25, depth: 0.5 })
  }

  // Per-effect values live as an unknown `motionPresets` key on the same
  // plugins[] entry. The look resolver ignores it; the widget owns it.
  function motionPresets() {
    var src = root.entry && root.entry.motionPresets
    var out = {}
    if (src && typeof src === "object") {
      for (var k in src) {
        var def = root.motionDefault(k)
        var hz = Number(src[k].hz)
        var depth = Number(src[k].depth)
        out[k] = {
          hz: isFinite(hz) ? hz : def.hz,
          depth: isFinite(depth) ? depth : def.depth
        }
      }
    }
    return out
  }

  function motionPreset(mode) {
    var saved = root.motionPresets()[mode]
    return saved ? saved : root.motionDefault(mode)
  }

  function motionValue(mode, key) {
    if (String(root.current("motion")) === mode && Object.prototype.hasOwnProperty.call(root.draft, key))
      return root.draft[key]
    var p = root.motionPreset(mode)
    return key === "motionHz" ? p.hz : p.depth
  }

  function previewMany(changes) {
    for (var k in changes) root.preview(k, changes[k])
  }

  function activateMotion(mode) {
    if (root.current("motion") === mode) {
      root.commit("motion", "none")
      return
    }
    var p = root.motionPreset(mode)
    var changes = { motion: mode, motionHz: p.hz, motionDepth: p.depth }
    root.previewMany(changes)
    root.queueEntry(root.buildEntry(changes, []))
  }

  function commitMotionValue(mode, key, value) {
    var presets = root.motionPresets()
    var p = root.motionPreset(mode)
    presets[mode] = {
      hz: key === "motionHz" ? value : p.hz,
      depth: key === "motionDepth" ? value : p.depth
    }
    var changes = { motionPresets: presets }
    if (String(root.current("motion")) === mode)
      changes[key] = value
    root.previewMany(changes)
    root.queueEntry(root.buildEntry(changes, []))
  }

  function resetMotion(mode) {
    var def = root.motionDefault(mode)
    var presets = root.motionPresets()
    presets[mode] = { hz: def.hz, depth: def.depth }
    var changes = { motionPresets: presets }
    if (String(root.current("motion")) === mode) {
      changes.motionHz = def.hz
      changes.motionDepth = def.depth
    }
    root.previewMany(changes)
    root.queueEntry(root.buildEntry(changes, []))
  }

  function toggleExpanded(key) {
    root.expandedKey = root.expandedKey === key ? "" : key
  }

  readonly property int maxColors: 5
  readonly property var gradientColors: Look.asColorList(root.current("gradient"))

  readonly property string editingColorValue: {
    var edit = root.colorEdit
    if (!edit) return ""
    if (edit.kind === "gradient") return String(root.gradientColors[edit.index] || "")
    return String(root.current(edit.key) || "")
  }

  function editGradientColor(index) {
    root.colorEdit = { kind: "gradient", index: index }
  }

  function editKeyColor(key) {
    root.colorEdit = { kind: "key", key: key }
  }

  function applyColorTheme(id) {
    root.colorTheme = id
    root.colorEdit = null
    var theme = ColorThemes.byId(id)
    var colorKeys = ["gradient", "gradientCw", "gradientPositions", "gradientPositionsCw", "colA", "colB", "baseColor"]
    if (!theme || !theme.look) {
      root.queueEntry(root.buildEntry({ colorTheme: id }, []))
      return
    }
    var changes = { colorTheme: id }
    for (var k in theme.look) changes[k] = theme.look[k]
    root.queueEntry(root.buildEntry(changes, colorKeys))
  }

  function syncColorTheme() {
    var saved = root.entry && root.entry.colorTheme ? String(root.entry.colorTheme) : "custom"
    if (saved !== root.colorTheme) root.colorTheme = saved
  }

  onEntryChanged: root.syncColorTheme()
  Component.onCompleted: root.syncColorTheme()

  function markCustomColor() {
    root.colorTheme = "custom"
  }

  function applyEditedColor(value) {
    var edit = root.colorEdit
    if (!edit || !value) return
    root.markCustomColor()
    if (edit.kind === "gradient") {
      var arr = root.gradientColors.slice()
      if (edit.index < 0 || edit.index >= arr.length) return
      arr[edit.index] = value
      root.commit("gradient", arr)
    } else {
      root.commit(edit.key, value)
    }
  }

  function addGradientColor() {
    if (root.gradientColors.length >= root.maxColors) return
    root.markCustomColor()
    var arr = root.gradientColors.slice()
    arr.push(arr.length ? arr[arr.length - 1] : "rgba(ffffffff)")
    root.commit("gradient", arr)
    root.editGradientColor(arr.length - 1)
  }

  function removeGradientColor(index) {
    var arr = root.gradientColors.slice()
    if (arr.length <= 1) return
    root.markCustomColor()
    arr.splice(index, 1)
    root.colorEdit = null
    root.commit("gradient", arr)
  }

  function close() {
    root.popupOpen = false
    root.draft = ({})
    root.colorEdit = null
    root.expandedKey = ""
  }

  function scrollToThumb(y) {
    var trackH = scrollTrack.height
    var thumbH = scrollThumb.height
    var maxScroll = Math.max(0, flick.contentHeight - flick.height)
    var frac = trackH > thumbH ? Math.max(0, Math.min(1, (y - thumbH / 2) / (trackH - thumbH))) : 0
    flick.contentY = frac * maxScroll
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
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(Style.space(470), Style.space(620))

    Flickable {
      id: flick
      anchors.fill: parent
      contentWidth: width
      contentHeight: settingsColumn.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
          var delta = event.pixelDelta.y * 2 || event.angleDelta.y / 120 * Style.space(54)
          if (delta === 0) {
            event.accepted = false
            return
          }
          var bottom = Math.max(0, flick.contentHeight - flick.height)
          flick.contentY = Math.max(0, Math.min(bottom, flick.contentY - delta))
          event.accepted = true
        }
      }

      Column {
        id: settingsColumn
        width: flick.width - Style.space(10)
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
            text: root.borderService && root.launcherPath ? "LIVE" : "SERVICE OFFLINE"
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
          text: "Release a slider to apply. Right-click resets it. The list scrolls without changing values."
          color: root.settingsInk
          opacity: 0.65
          wrapMode: Text.WordWrap
          font.family: root.settingsFont
          font.pixelSize: Style.font.caption
        }

        PanelSeparator { foreground: root.settingsInk }

        SectionLabel { text: "EFFECTS" }

        PanelSeparator { foreground: root.settingsInk }

        SectionLabel { text: "MOTION" }

        Repeater {
          model: root.motionEffects

          delegate: Column {
            id: motionRow
            required property var modelData
            width: settingsColumn.width
            spacing: Style.space(5)

            readonly property bool active: String(root.current("motion")) === modelData.mode
            readonly property bool expanded: root.expandedKey === "motion:" + modelData.mode

            Item {
              width: parent.width
              height: Math.max(motionLabel.implicitHeight, motionSwitch.implicitHeight, motionChevron.implicitHeight)

              Text {
                id: motionLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: motionRow.modelData.label
                color: root.settingsInk
                opacity: motionRow.active ? 1 : 0.7
                font.family: root.settingsFont
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              ToggleSwitch {
                id: motionSwitch
                anchors.right: motionChevron.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                checked: motionRow.active
                foreground: root.settingsInk
                interactive: false
              }

              Text {
                id: motionChevron
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(20)
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
                text: motionRow.expanded ? "󰅃" : "󰅀"
                color: root.settingsInk
                opacity: 0.65
                font.family: root.settingsFont
                font.pixelSize: Style.font.caption

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.toggleExpanded("motion:" + motionRow.modelData.mode)
                }
              }

              MouseArea {
                anchors.fill: parent
                anchors.rightMargin: Style.space(28)
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activateMotion(motionRow.modelData.mode)
              }
            }

            Column {
              width: parent.width
              spacing: Style.space(5)
              visible: motionRow.expanded

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: motionRow.modelData.desc
                color: root.settingsInk
                opacity: 0.6
                wrapMode: Text.WordWrap
                font.family: root.settingsFont
                font.pixelSize: Style.font.caption
              }

              MotionSlider { effectMode: motionRow.modelData.mode; settingKey: "motionHz"; label: "RATE" }
              MotionSlider { effectMode: motionRow.modelData.mode; settingKey: "motionDepth"; label: "DEPTH" }

              Button {
                width: parent.width
                text: "RESET TO DEFAULT"
                foreground: root.settingsInk
                bordered: true
                onClicked: root.resetMotion(motionRow.modelData.mode)
              }
            }
          }
        }

        PanelSeparator { foreground: root.settingsInk }

        SectionLabel { text: "RING" }

        EffectRow {
          title: "BORDER & PULSE"
          showToggle: false
          expanded: root.expandedKey === "ring"
          onExpandToggled: root.toggleExpanded("ring")

          SliderSetting { settingKey: "borderSize"; label: "BORDER SIZE" }
          ToggleSetting { settingKey: "activeOnly"; label: "ACTIVE WINDOW ONLY" }
          ToggleSetting { settingKey: "pulse"; label: "PULSE" }
          SliderSetting { settingKey: "pulseHz"; label: "PULSE RATE" }
        }

        EffectRow {
          title: "SHINY"
          active: root.current("effect") === "shiny"
          expanded: root.expandedKey === "shiny"
          onActivated: root.commit("effect", "shiny")
          onExpandToggled: root.toggleExpanded("shiny")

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

        EffectRow {
          title: "RIPPLE"
          active: root.current("effect") === "ripple"
          expanded: root.expandedKey === "ripple"
          onActivated: root.commit("effect", "ripple")
          onExpandToggled: root.toggleExpanded("ripple")

          SliderSetting { settingKey: "rippleFreq"; label: "RIPPLE FREQUENCY" }
          SliderSetting { settingKey: "rippleSpeed"; label: "RIPPLE SPEED" }
          SliderSetting { settingKey: "rippleGain"; label: "RIPPLE GAIN" }
          SliderSetting { settingKey: "ripplePower"; label: "RIPPLE POWER" }
          SliderSetting { settingKey: "rippleOriginX"; label: "ORIGIN X" }
          SliderSetting { settingKey: "rippleOriginY"; label: "ORIGIN Y" }
          SliderSetting { settingKey: "rippleFade"; label: "RIPPLE FADE" }
        }

        PanelSeparator { foreground: root.settingsInk }

        SectionLabel { text: "COLORS" }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: "COLOR THEME"
          color: root.settingsInk
          opacity: 0.55
          font.family: root.settingsFont
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        // Inline chips, not a popup: the theme list stays fully visible near
        // the bottom of the screen where a dropdown would be clipped.
        Flow {
          width: parent.width
          spacing: Style.space(5)

          Repeater {
            model: ColorThemes.options()

            delegate: Button {
              required property var modelData
              text: modelData.label
              foreground: root.settingsInk
              bordered: true
              selected: root.colorTheme === modelData.value
              onClicked: root.applyColorTheme(modelData.value)
            }
          }
        }

        Text {
          width: parent.width
          visible: root.colorThemeLocked
          textFormat: Text.PlainText
          text: "Preset theme applied. Choose CUSTOM to edit or match your Omarchy theme."
          color: root.settingsInk
          opacity: 0.55
          wrapMode: Text.WordWrap
          font.family: root.settingsFont
          font.pixelSize: Style.font.caption
        }

        Flow {
          width: parent.width
          spacing: Style.space(5)
          visible: !root.colorThemeLocked

          Repeater {
            model: root.gradientColors

            delegate: Rectangle {
              required property var modelData
              required property int index
              width: Style.space(24)
              height: width
              radius: Style.cornerRadius
              color: Look.toQtColor(modelData)
              border.width: Math.max(1, Style.space(root.colorEdit && root.colorEdit.kind === "gradient" && root.colorEdit.index === index ? 2 : 1))
              border.color: root.colorEdit && root.colorEdit.kind === "gradient" && root.colorEdit.index === index
                ? root.settingsInk : Qt.darker(root.settingsInk, 1.4)

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.editGradientColor(index)
              }
            }
          }

          Button {
            width: Style.space(28)
            height: Style.space(24)
            text: "+"
            foreground: root.settingsInk
            bordered: true
            enabled: !root.colorThemeLocked && root.gradientColors.length < root.maxColors
            opacity: enabled ? 1 : 0.4
            onClicked: root.addGradientColor()
          }
        }

        Text {
          width: parent.width
          visible: !root.colorThemeLocked
          textFormat: Text.PlainText
          text: root.gradientColors.length + " / " + root.maxColors + " colors"
          color: root.settingsInk
          opacity: 0.55
          font.family: root.settingsFont
          font.pixelSize: Style.font.caption
        }

        Column {
          width: parent.width
          spacing: Style.space(5)
          visible: !root.colorThemeLocked

          Button {
            width: parent.width
            text: "REMOVE SELECTED COLOR"
            foreground: root.settingsInk
            bordered: true
            enabled: !root.colorThemeLocked && root.colorEdit && root.colorEdit.kind === "gradient" && root.gradientColors.length > 1
            opacity: enabled ? 1 : 0.4
            onClicked: if (root.colorEdit) root.removeGradientColor(root.colorEdit.index)
          }

          Button {
            width: parent.width
            text: "MATCH OMARCHY THEME"
            foreground: root.settingsInk
            bordered: true
            onClicked: {
              root.colorEdit = null
              root.colorTheme = "custom"
              root.resetKeys(["gradient", "gradientCw", "gradientPositions", "gradientPositionsCw", "colA", "colB", "baseColor"])
            }
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: "Clears color overrides so the Omarchy theme drives windows and shell chrome."
            color: root.settingsInk
            opacity: 0.55
            wrapMode: Text.WordWrap
            font.family: root.settingsFont
            font.pixelSize: Style.font.caption
          }
        }

        Text {
          width: parent.width
          visible: root.gradientColors.length >= 2
          textFormat: Text.PlainText
          text: "With two or more ramp colors, the highlight and shoulder swatches are unused."
          color: root.settingsInk
          opacity: 0.55
          wrapMode: Text.WordWrap
          font.family: root.settingsFont
          font.pixelSize: Style.font.caption
        }

        Repeater {
          model: root.visibleColorTargets

          delegate: Item {
            required property var modelData
            width: settingsColumn.width
            height: Math.max(targetLabel.implicitHeight, targetSwatch.height)
            visible: !root.colorThemeLocked

            Text {
              id: targetLabel
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.label
              color: root.settingsInk
              opacity: 0.7
              font.family: root.settingsFont
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Rectangle {
              id: targetSwatch
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(24)
              height: width
              radius: Style.cornerRadius
              color: Look.toQtColor(root.current(modelData.key))
              border.width: Math.max(1, Style.space(root.colorEdit && root.colorEdit.kind === "key" && root.colorEdit.key === modelData.key ? 2 : 1))
              border.color: root.colorEdit && root.colorEdit.kind === "key" && root.colorEdit.key === modelData.key
                ? root.settingsInk : Qt.darker(root.settingsInk, 1.4)

              MouseArea {
                anchors.fill: parent
                enabled: !root.colorThemeLocked
                cursorShape: Qt.PointingHandCursor
                onClicked: root.editKeyColor(modelData.key)
              }
            }
          }
        }

        ColorEditor {
          width: parent.width
          bar: root.bar
          visible: root.colorEdit !== null && !root.colorThemeLocked
          colorValue: root.editingColorValue
          onEdited: function(value) { root.applyEditedColor(value) }
        }
      }
    }

    Rectangle {
      id: scrollTrack
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: Style.space(4)
      color: "transparent"

      Rectangle {
        id: scrollThumb
        width: parent.width
        radius: width / 2
        color: root.settingsInk
        opacity: flick.contentHeight > flick.height ? 0.35 : 0
        y: flick.visibleArea.yPosition * scrollTrack.height
        height: Math.max(Style.space(24), flick.visibleArea.heightRatio * scrollTrack.height)
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: function(mouse) { root.scrollToThumb(mouse.y) }
        onPositionChanged: function(mouse) { if (pressed) root.scrollToThumb(mouse.y) }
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

  // One effect per row: toggle, chevron, and its own settings body. Only the
  // color editor stays outside these dropdowns.
  component EffectRow: Column {
    id: effectRow
    property string title: ""
    property bool active: false
    property bool expanded: false
    property bool showToggle: true
    signal activated()
    signal expandToggled()
    default property alias content: body.data

    width: parent ? parent.width : 0
    spacing: Style.space(5)

    Item {
      width: parent.width
      height: Math.max(effectTitle.implicitHeight, effectSwitch.implicitHeight, effectChevron.implicitHeight)

      Text {
        id: effectTitle
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: effectRow.title
        color: root.settingsInk
        opacity: effectRow.active ? 1 : 0.7
        font.family: root.settingsFont
        font.pixelSize: Style.font.caption
        font.bold: true
      }

      ToggleSwitch {
        id: effectSwitch
        visible: effectRow.showToggle
        anchors.right: effectChevron.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        checked: effectRow.active
        foreground: root.settingsInk
        interactive: false
      }

      Text {
        id: effectChevron
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(20)
        horizontalAlignment: Text.AlignRight
        textFormat: Text.PlainText
        text: effectRow.expanded ? "󰅃" : "󰅀"
        color: root.settingsInk
        opacity: 0.65
        font.family: root.settingsFont
        font.pixelSize: Style.font.caption

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: effectRow.expandToggled()
        }
      }

      MouseArea {
        anchors.fill: parent
        anchors.rightMargin: Style.space(28)
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (effectRow.showToggle) effectRow.activated()
          else effectRow.expandToggled()
        }
      }
    }

    Column {
      id: body
      width: parent.width
      spacing: Style.space(5)
      visible: effectRow.expanded
    }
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

    FxSlider {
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

  component MotionSlider: Column {
    id: row
    property string effectMode: ""
    property string settingKey: ""
    property string label: ""
    readonly property var range: Look.FLOAT_RANGE[row.settingKey] || ({ min: 0, max: 1 })

    width: parent ? parent.width : 0
    spacing: Style.space(4)

    Item {
      width: parent.width
      height: Math.max(motionLabel.implicitHeight, motionValueText.implicitHeight)

      Text {
        id: motionLabel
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
        id: motionValueText
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.formatValue(row.settingKey, motionSlider.dragging
          ? motionSlider.liveValue : root.motionValue(row.effectMode, row.settingKey))
        color: root.settingsInk
        opacity: 0.75
        font.family: root.settingsFont
        font.pixelSize: Style.font.caption
      }
    }

    FxSlider {
      id: motionSlider
      width: parent.width
      bar: root.bar
      minimum: row.range.min
      maximum: row.range.max
      step: Math.max(0.001, (row.range.max - row.range.min) / 100)
      value: root.motionValue(row.effectMode, row.settingKey)
      onMoved: function(value) {
        if (String(root.current("motion")) === row.effectMode)
          root.preview(row.settingKey, value)
      }
      onReleased: function(value) { root.commitMotionValue(row.effectMode, row.settingKey, value) }
      onRightClicked: root.resetMotion(row.effectMode)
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
