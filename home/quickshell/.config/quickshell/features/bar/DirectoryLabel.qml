import QtQuick

// The text of a DirectoryText as it draws it at rest. The label and its effects all use this one, so an effect's
// glyphs sit exactly where the resting ones do.
Text {
    id: root

    required property var host
    // The string on screen, elision applied.
    readonly property string drawn: root.truncated ? metrics.elidedText : root.text

    width: host.width
    anchors.verticalCenter: parent.verticalCenter
    elide: host.elide
    text: host.text
    color: host.color
    font.family: host.font_family
    font.pixelSize: host.font_size

    TextMetrics {
        id: metrics
        text: root.text
        font: root.font
        elide: root.elide
        elideWidth: root.width
    }
}
