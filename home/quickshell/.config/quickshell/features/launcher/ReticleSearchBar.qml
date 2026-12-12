import QtQuick
import qs.theme

// The picker's search line in the Reticle look: an outlined box with a faint accent tint, the edge turning accent while
// the picker takes typing. The mode sits in a small boxed badge at the right with the result count after it. The
// caller's TextInput, glyph and status text sit over it and stop `readout_width` short of the right edge.
Item {
    id: root

    property bool insert: false
    property string mode_label: ""
    property string count: ""
    readonly property real readout_width: readout_row.width + Style.px(8)

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Style.text_accent, 0.06)
        border.width: 1
        border.color: root.insert ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)
    }

    Row {
        id: readout_row
        anchors.right: parent.right
        anchors.rightMargin: Style.px(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.px(8)

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: mode_text.implicitWidth + Style.px(12)
            height: mode_text.implicitHeight + Style.px(6)
            color: "transparent"
            border.width: 1
            border.color: root.insert ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)

            Text {
                id: mode_text
                anchors.centerIn: parent
                text: root.mode_label
                color: root.insert ? Style.text_accent : Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-5)
                font.letterSpacing: 1.5
            }
        }

        Text {
            visible: root.count !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.count
            color: Style.text_muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-4)
        }
    }
}
