import QtQuick
import qs.theme
import qs.ui.frames

// One monitor in the peak overview: a hairline panel with small corner ticks, a label row (a dash tick, the name, the
// size and orientation at the right) and, in a screen pick, the accent edge and brackets of the whole-monitor pick.
// The filmstrip view draws only the label and the rule under it.
Item {
    id: root

    property string name: ""
    // Size and orientation, drawn at the right of the label row.
    property string meta: ""
    property bool holds_selection: false
    property bool screen_pick_hit: false
    property bool filmstrip: false
    // Height of the label row, so the tiles Layout places below it clear the text.
    property real label_height: Style.px(20)

    readonly property color edge: root.holds_selection ? Style.text_accent : Qt.alpha(Style.text_fg, 0.22)

    Rectangle {
        anchors.fill: parent
        visible: !root.filmstrip
        color: "transparent"
        border.width: 1
        border.color: root.edge
    }

    CornerBrackets {
        anchors.fill: parent
        visible: !root.filmstrip
        color: root.holds_selection ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)
        inset: 0
        arm: Style.px(5)
        all_corners: true
    }

    Rectangle {
        visible: root.filmstrip
        y: root.label_height
        width: parent.width
        height: 1
        color: root.holds_selection ? Style.text_accent : Qt.alpha(Style.text_fg, 0.22)
    }

    Row {
        x: Style.px(10)
        y: root.filmstrip ? 0 : Style.px(6)
        height: root.label_height - Style.px(6)
        spacing: Style.px(6)

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.px(6)
            height: 1
            color: root.holds_selection ? Style.text_accent : Style.text_muted
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.name
            color: root.holds_selection ? Style.text_accent : Style.text_fg
            font.family: Style.number_font
            font.pixelSize: Style.fs(-3)
            font.letterSpacing: 1
        }
    }

    Text {
        visible: root.meta !== ""
        anchors.right: parent.right
        anchors.rightMargin: Style.px(10)
        y: root.filmstrip ? 0 : Style.px(6)
        height: root.label_height - Style.px(6)
        verticalAlignment: Text.AlignVCenter
        text: root.meta
        color: Style.text_muted
        font.family: Style.number_font
        font.pixelSize: Style.fs(-5)
        font.letterSpacing: 2
    }

    Rectangle {
        anchors.fill: parent
        visible: root.screen_pick_hit
        color: Style.selection_bg
        border.width: 2
        border.color: Style.text_accent

        CornerBrackets {
            anchors.fill: parent
            color: Style.text_accent
            inset: 3
            arm: Math.min(16, parent.width / 4)
            all_corners: true
        }
    }
}
