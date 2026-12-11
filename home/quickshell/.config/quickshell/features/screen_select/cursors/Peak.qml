pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.frames
import qs.features.screenshot

// Peak reticle: a 36px box of corner brackets around a gap crosshair, and a boxed X/Y readout beside it.
Item {
    id: root

    required property string screen_name
    required property point origin
    required property bool target_mode

    property point at: Screenshot.cursor_point
    property bool shown: Screenshot.phase === "select" && Screenshot.cursor_screen === root.screen_name
    readonly property int cx: Math.round(root.at.x)
    readonly property int cy: Math.round(root.at.y)
    readonly property int box: 36
    readonly property int tick_gap: 3
    readonly property int tick_len: 6
    readonly property color ink: Style.text_fg
    readonly property color ink_40: Qt.alpha(Style.text_fg, 0.4)
    // Past the right or top edge the tag swaps sides so it stays on screen.
    readonly property bool tag_left: root.cx + root.box / 2 + 8 + tag.width > root.width
    readonly property bool tag_below: root.cy - root.box - 4 < 0

    function pad4(v) {
        const n = Math.round(v);
        return (n < 0 ? "-" : "") + String(Math.abs(n)).padStart(4, "0");
    }

    visible: Style.picker_skin === "peak" && root.shown && !root.target_mode

    CornerBrackets {
        x: root.cx - root.box / 2
        y: root.cy - root.box / 2
        width: root.box
        height: root.box
        color: root.ink
        inset: 0
        arm: 9
        all_corners: true
    }

    Repeater {
        model: [[-root.tick_gap - root.tick_len, 0, root.tick_len, 1], [root.tick_gap + 1, 0, root.tick_len, 1], [0, -root.tick_gap - root.tick_len, 1, root.tick_len], [0, root.tick_gap + 1, 1, root.tick_len]]

        Rectangle {
            required property var modelData
            x: root.cx + modelData[0]
            y: root.cy + modelData[1]
            width: modelData[2]
            height: modelData[3]
            color: root.ink
        }
    }

    Rectangle {
        id: tag
        x: root.tag_left ? root.cx - root.box / 2 - 8 - width : root.cx + root.box / 2 + 8
        y: root.tag_below ? root.cy + root.box / 2 + 4 : root.cy - root.box + 2
        width: tag_row.implicitWidth + 14
        height: tag_row.implicitHeight + 4
        color: Style.frame_color
        border.width: 1
        border.color: root.ink_40

        Row {
            id: tag_row
            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: [["X " + root.pad4(root.origin.x + root.at.x), root.ink], ["/", root.ink_40], ["Y " + root.pad4(root.origin.y + root.at.y), root.ink]]

                Text {
                    required property var modelData
                    text: modelData[0]
                    color: modelData[1]
                    font.family: Style.mono_font
                    font.pixelSize: Style.fs(-3)
                    font.letterSpacing: 1.3
                }
            }
        }
    }
}
