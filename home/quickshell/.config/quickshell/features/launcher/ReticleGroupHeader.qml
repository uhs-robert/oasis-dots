import QtQuick
import qs.theme

// A group label in the Reticle look: a short dash, the label in dim caps, then a hairline to the right edge.
Item {
    id: root

    property string text: ""

    implicitHeight: label.implicitHeight

    Rectangle {
        id: dash
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.px(14)
        height: 1
        color: Qt.alpha(Style.text_fg, 0.4)
    }

    Text {
        id: label
        anchors.left: dash.right
        anchors.leftMargin: Style.px(8)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.width - dash.width - Style.px(40))
        elide: Text.ElideRight
        text: root.text
        textFormat: Text.PlainText
        color: Style.text_muted
        font.family: Style.number_font
        font.pixelSize: Style.fs(-5)
        font.letterSpacing: 2
        font.capitalization: Font.AllUppercase
    }

    Rectangle {
        anchors.left: label.right
        anchors.leftMargin: Style.px(8)
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 1
        color: Qt.alpha(Style.text_fg, 0.22)
    }
}
