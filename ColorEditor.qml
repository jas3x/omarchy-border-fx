import QtQuick
import qs.Commons
import "qml/Look.js" as Look

// Compact RGBA editor for one look color. Emits the Hyprland rgba() string
// only on release, so dragging does not rewrite shell.json every pixel.
Column {
  id: root

  property QtObject bar: null
  property string colorValue: "rgba(ffffffff)"
  signal edited(string value)

  readonly property var fallback: ({ r: 1, g: 1, b: 1, a: 1 })
  property var draft: Look.parseHyprColor(colorValue) || fallback
  property bool dragging: false

  width: parent ? parent.width : 0
  spacing: Style.space(6)

  onColorValueChanged: {
    if (!root.dragging)
      root.draft = Look.parseHyprColor(root.colorValue) || root.fallback
  }

  function setChannel(channel, value) {
    var next = {
      r: root.draft.r,
      g: root.draft.g,
      b: root.draft.b,
      a: root.draft.a
    }
    next[channel] = Math.max(0, Math.min(1, Number(value) / 255))
    root.draft = next
  }

  function channel255(channel) {
    return Math.round((root.draft[channel] || 0) * 255)
  }

  function commit() {
    root.dragging = false
    root.edited(Look.toHyprRgba(root.draft))
  }

  Item {
    width: parent.width
    height: Math.max(swatch.height, hexText.implicitHeight)

    Rectangle {
      id: swatch
      width: Style.space(28)
      height: width
      radius: Style.cornerRadius
      color: Qt.rgba(root.draft.r, root.draft.g, root.draft.b, root.draft.a)
      border.width: Math.max(1, Style.space(1))
      border.color: Qt.darker(root.bar ? root.bar.foreground : "#ffffff", 1.3)
    }

    Text {
      id: hexText
      anchors.left: swatch.right
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: Look.toHyprRgba(root.draft)
      color: root.bar ? root.bar.foreground : "#ffffff"
      opacity: 0.75
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.caption
    }
  }

  Repeater {
    model: [
      { key: "r", label: "RED" },
      { key: "g", label: "GREEN" },
      { key: "b", label: "BLUE" },
      { key: "a", label: "ALPHA" }
    ]

    delegate: Column {
      required property var modelData
      width: root.width
      spacing: Style.space(2)

      Item {
        width: parent.width
        height: Math.max(channelLabel.implicitHeight, channelValue.implicitHeight)

        Text {
          id: channelLabel
          textFormat: Text.PlainText
          text: modelData.label
          color: root.bar ? root.bar.foreground : "#ffffff"
          opacity: 0.65
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          id: channelValue
          anchors.right: parent.right
          textFormat: Text.PlainText
          text: String(root.channel255(modelData.key))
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
        maximum: 255
        step: 1
        integer: true
        value: root.channel255(modelData.key)
        onMoved: function(value) {
          root.dragging = true
          root.setChannel(modelData.key, value)
        }
        onReleased: function(value) {
          root.setChannel(modelData.key, value)
          root.commit()
        }
      }
    }
  }
}
