import QtQuick
import qs.Commons
import "qml/Look.js" as Look

// Photo-editor style color picker: hue around a wheel, saturation from the
// radius, then value and alpha sliders. The wheel only previews; the color is
// written back when the pointer or a slider is released.
Column {
  id: root

  property QtObject bar: null
  property string colorValue: "rgba(ffffffff)"
  signal edited(string value)

  readonly property var fallback: ({ r: 1, g: 1, b: 1, a: 1 })
  property real hue: 0
  property real saturation: 0
  property real brightness: 1
  property real alpha: 1
  property bool picking: false

  width: parent ? parent.width : 0
  spacing: Style.space(6)

  function syncFromValue() {
    if (root.picking) return
    var c = Look.parseHyprColor(root.colorValue) || root.fallback
    var hsv = root.rgbToHsv(c)
    root.hue = hsv.h
    root.saturation = hsv.s
    root.brightness = hsv.v
    root.alpha = c.a
  }

  onColorValueChanged: root.syncFromValue()
  Component.onCompleted: root.syncFromValue()

  function rgbToHsv(c) {
    var r = Number(c.r) || 0
    var g = Number(c.g) || 0
    var b = Number(c.b) || 0
    var max = Math.max(r, g, b)
    var min = Math.min(r, g, b)
    var d = max - min
    var h = 0
    if (d > 0) {
      if (max === r) h = ((g - b) / d) % 6
      else if (max === g) h = (b - r) / d + 2
      else h = (r - g) / d + 4
      h /= 6
      if (h < 0) h += 1
    }
    return { h: h, s: max === 0 ? 0 : d / max, v: max }
  }

  function hsvToRgb(h, s, v) {
    var i = Math.floor(h * 6)
    var f = h * 6 - i
    var p = v * (1 - s)
    var q = v * (1 - f * s)
    var t = v * (1 - (1 - f) * s)
    switch (i % 6) {
    case 0: return { r: v, g: t, b: p }
    case 1: return { r: q, g: v, b: p }
    case 2: return { r: p, g: v, b: t }
    case 3: return { r: p, g: q, b: v }
    case 4: return { r: t, g: p, b: v }
    default: return { r: v, g: p, b: q }
    }
  }

  function rgba() {
    var rgb = root.hsvToRgb(root.hue, root.saturation, root.brightness)
    return { r: rgb.r, g: rgb.g, b: rgb.b, a: root.alpha }
  }

  function emitColor() {
    root.edited(Look.toHyprRgba(root.rgba()))
  }

  function pickAt(x, y, wheel) {
    var cx = wheel.width / 2
    var cy = wheel.height / 2
    var dx = x - cx
    var dy = y - cy
    var radius = Math.max(1, Math.min(cx, cy) - Style.space(4))
    var distance = Math.sqrt(dx * dx + dy * dy)
    root.saturation = Math.max(0, Math.min(1, distance / radius))
    var angle = Math.atan2(dy, dx) / (Math.PI * 2)
    if (angle < 0) angle += 1
    root.hue = angle
  }

  Item {
    width: parent.width
    height: Math.max(preview.height, hexText.implicitHeight)

    Rectangle {
      id: preview
      width: Style.space(30)
      height: width
      radius: Style.cornerRadius
      color: Qt.rgba(root.rgba().r, root.rgba().g, root.rgba().b, root.alpha)
      border.width: Math.max(1, Style.space(1))
      border.color: Qt.darker(root.bar ? root.bar.foreground : "#ffffff", 1.3)
    }

    Text {
      id: hexText
      anchors.left: preview.right
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: Look.toHyprRgba(root.rgba())
      color: root.bar ? root.bar.foreground : "#ffffff"
      opacity: 0.75
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.caption
    }
  }

  Item {
    id: wheel

    width: Math.min(parent.width, Style.space(190))
    height: width
    anchors.horizontalCenter: parent.horizontalCenter

    readonly property real markerRadius: Math.max(1, Math.min(width, height) / 2 - Style.space(4))
    readonly property real markerAngle: root.hue * Math.PI * 2

    Canvas {
      anchors.fill: parent
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()

      onPaint: {
        var ctx = getContext("2d")
        var w = width
        var h = height
        var cx = w / 2
        var cy = h / 2
        var r = Math.max(1, Math.min(cx, cy) - Style.space(4))
        ctx.clearRect(0, 0, w, h)
        for (var i = 0; i < 360; i++) {
          var a0 = (i - 0.7) * Math.PI / 180
          var a1 = (i + 0.7) * Math.PI / 180
          ctx.beginPath()
          ctx.moveTo(cx, cy)
          ctx.arc(cx, cy, r, a0, a1)
          ctx.closePath()
          ctx.fillStyle = Qt.hsva(i / 360, 1, 1, 1)
          ctx.fill()
        }
        var g = ctx.createRadialGradient(cx, cy, 0, cx, cy, r)
        g.addColorStop(0, "rgba(255,255,255,1)")
        g.addColorStop(1, "rgba(255,255,255,0)")
        ctx.fillStyle = g
        ctx.beginPath()
        ctx.arc(cx, cy, r, 0, Math.PI * 2)
        ctx.fill()
      }
    }

    Rectangle {
      width: Style.space(12)
      height: width
      radius: width / 2
      color: Qt.rgba(root.rgba().r, root.rgba().g, root.rgba().b, 1)
      border.width: Math.max(2, Style.space(2))
      border.color: root.bar ? root.bar.foreground : "#ffffff"
      x: wheel.width / 2 + Math.cos(wheel.markerAngle) * wheel.markerRadius * root.saturation - width / 2
      y: wheel.height / 2 + Math.sin(wheel.markerAngle) * wheel.markerRadius * root.saturation - height / 2
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.CrossCursor
      preventStealing: true
      onPressed: function(mouse) {
        root.picking = true
        root.pickAt(mouse.x, mouse.y, wheel)
      }
      onPositionChanged: function(mouse) {
        if (pressed) root.pickAt(mouse.x, mouse.y, wheel)
      }
      onReleased: function(mouse) {
        root.pickAt(mouse.x, mouse.y, wheel)
        root.picking = false
        root.emitColor()
      }
      onCanceled: root.picking = false
    }
  }

  SliderRow {
    label: "BRIGHTNESS"
    text: Math.round(root.brightness * 100) + "%"
    value: root.brightness
    onMoved: function(value) { root.brightness = value }
    onReleased: function(value) {
      root.brightness = value
      root.emitColor()
    }
  }

  SliderRow {
    label: "ALPHA"
    text: Math.round(root.alpha * 100) + "%"
    value: root.alpha
    onMoved: function(value) { root.alpha = value }
    onReleased: function(value) {
      root.alpha = value
      root.emitColor()
    }
  }

  component SliderRow: Column {
    id: row
    property string label: ""
    property string text: ""
    property real value: 0
    signal moved(real value)
    signal released(real value)

    width: parent ? parent.width : 0
    spacing: Style.space(2)

    Item {
      width: parent.width
      height: Math.max(rowLabel.implicitHeight, rowValue.implicitHeight)

      Text {
        id: rowLabel
        textFormat: Text.PlainText
        text: row.label
        color: root.bar ? root.bar.foreground : "#ffffff"
        opacity: 0.65
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: true
      }

      Text {
        id: rowValue
        anchors.right: parent.right
        textFormat: Text.PlainText
        text: row.text
        color: root.bar ? root.bar.foreground : "#ffffff"
        opacity: 0.7
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    FxSlider {
      width: parent.width
      bar: root.bar
      minimum: 0
      maximum: 1
      step: 0.01
      value: row.value
      onMoved: function(value) { row.moved(value) }
      onReleased: function(value) { row.released(value) }
    }
  }
}
