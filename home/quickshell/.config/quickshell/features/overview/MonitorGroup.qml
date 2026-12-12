import QtQuick
import qs.theme
import qs.ui.frames

// One monitor in the Reticle overview: a hairline panel with small corner ticks, a label row (a dash tick, the name, the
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
        visible: root.screen_pick_hit
        // Behind the header so an opaque selection fill cannot hide the name; an inverse style keeps only the edge.
        color: Style.selection_inverse ? "transparent" : Style.selection_bg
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

    readonly property real name_x: Style.px(22)
    readonly property real meta_room: root.width - root.name_x - Style.px(10) - Style.px(48)
    // The size text gives way before the name does, so a narrow group never runs its header into the next group.
    readonly property bool meta_fits: root.meta !== "" && meta_text.implicitWidth + Style.px(8) <= root.meta_room

    Rectangle {
        x: Style.px(10)
        y: (root.filmstrip ? 0 : Style.px(6)) + (root.label_height - Style.px(6)) / 2
        width: Style.px(6)
        height: 1
        color: root.holds_selection ? Style.text_accent : Style.text_muted
    }

    Text {
        x: root.name_x
        y: root.filmstrip ? 0 : Style.px(6)
        width: Math.max(0, root.width - root.name_x - Style.px(10) - (root.meta_fits ? meta_text.implicitWidth + Style.px(8) : 0))
        height: root.label_height - Style.px(6)
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: root.name
        color: root.holds_selection ? Style.text_accent : Style.text_fg
        font.family: Style.number_font
        font.pixelSize: Style.fs(-3)
        font.letterSpacing: 1
    }

    Text {
        id: meta_text
        visible: root.meta_fits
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
}
