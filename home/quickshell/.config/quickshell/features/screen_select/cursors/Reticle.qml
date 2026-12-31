pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.frames
import qs.features.screenshot

// Reticle: a box of corner brackets round the aim, graduated survey lines from it to the screen edges, and a boxed X/Y readout.
Item {
    id: root

    required property string screen_name
    required property point origin
    required property bool target_mode

    property point at: Screenshot.cursor_point
    property bool shown: Screenshot.phase === "select" && Screenshot.cursor_screen === root.screen_name
    readonly property int cx: Math.round(root.at.x)
    readonly property int cy: Math.round(root.at.y)
    // Off draws only the small 36px reticle, for an overlay that marks the pointer rather than picks a spot.
    property bool survey: true
    // Half-size of the square round the aim that zoom mode masks out of this layer, 0 for none; marks inside it never show.
    property int clear: 0
    readonly property int half: root.survey ? Math.max(root.clear + 4, 18) : 18
    readonly property int box: 2 * root.half
    readonly property int tick_gap: 3
    readonly property int tick_len: 6
    readonly property color ink: Style.text_fg
    readonly property color ink_40: Qt.alpha(Style.text_fg, 0.4)
    // Past the right or top edge the tag swaps sides so it stays on screen.
    readonly property bool tag_left: root.cx + root.half + 8 + tag.width > root.width
    readonly property int tag_y: root.survey ? root.cy - root.half - tag.height - 2 : root.cy - root.box + 2
    readonly property bool tag_below: root.survey ? root.tag_y < 0 : root.cy - root.box - 4 < 0

    function pad4(v) {
        const n = Math.round(v);
        return (n < 0 ? "-" : "") + String(Math.abs(n)).padStart(4, "0");
    }

    visible: Style.picker_skin === "reticle" && root.shown && !root.target_mode

    // The survey marks carry a 1px dark casing: the pale ink alone disappears on light content.
    component Mark: Rectangle {
        id: mark

        property color ink: root.ink

        color: root.survey ? Qt.alpha(Theme.bg_crust, 0.9) : mark.ink

        Rectangle {
            visible: root.survey
            anchors.fill: parent
            anchors.margins: 1
            color: mark.ink
        }
    }

    // One ray per direction, left, right, up, down.
    Repeater {
        model: root.survey ? [[-1, 0], [1, 0], [0, -1], [0, 1]] : []

        Item {
            id: ray
            required property var modelData
            readonly property int dx: ray.modelData[0]
            readonly property int dy: ray.modelData[1]
            readonly property bool flat: ray.dy === 0
            readonly property int start: root.half + 4
            readonly property int end: ray.flat ? (ray.dx < 0 ? root.cx : root.width - root.cx) : (ray.dy < 0 ? root.cy : root.height - root.cy)
            readonly property int length: Math.max(0, ray.end - ray.start)

            Mark {
                visible: ray.length > 0
                x: ray.flat ? root.cx + (ray.dx < 0 ? -ray.end : ray.start) : root.cx - 2
                y: ray.flat ? root.cy - 2 : root.cy + (ray.dy < 0 ? -ray.end : ray.start)
                width: ray.flat ? ray.length : 4
                height: ray.flat ? 4 : ray.length
            }

            // Graduations every 10px over the first 100px, every fifth one long.
            Repeater {
                model: 10

                Mark {
                    id: graduation
                    required property int index
                    readonly property int out: ray.start + (graduation.index + 1) * 10
                    readonly property int reach: (graduation.index + 1) % 5 === 0 ? 15 : 9

                    x: ray.flat ? root.cx + ray.dx * graduation.out - 2 : root.cx - Math.ceil(graduation.reach / 2)
                    y: ray.flat ? root.cy - Math.ceil(graduation.reach / 2) : root.cy + ray.dy * graduation.out - 2
                    width: ray.flat ? 4 : graduation.reach + 1
                    height: ray.flat ? graduation.reach + 1 : 4
                }
            }
        }
    }

    CornerBrackets {
        visible: !root.survey
        x: root.cx - root.half
        y: root.cy - root.half
        width: root.box
        height: root.box
        color: root.ink
        inset: 0
        arm: 9
        all_corners: true
    }

    Repeater {
        model: root.survey ? [[-1, -1], [1, -1], [-1, 1], [1, 1]] : []

        Item {
            id: corner
            required property var modelData
            readonly property int sx: corner.modelData[0]
            readonly property int sy: corner.modelData[1]
            readonly property int px: root.cx + corner.sx * root.half
            readonly property int py: root.cy + corner.sy * root.half

            Mark {
                x: corner.sx < 0 ? corner.px - 2 : corner.px - 9
                y: corner.py - 2
                width: 11
                height: 4
            }

            Mark {
                x: corner.px - 2
                y: corner.sy < 0 ? corner.py - 2 : corner.py - 9
                width: 4
                height: 11
            }
        }
    }

    // The aim ticks, round an open centre pixel. Under a mask they would not show.
    Repeater {
        model: root.clear > 0 ? [] : [[-root.tick_gap - root.tick_len, 0, root.tick_len, 1], [root.tick_gap + 1, 0, root.tick_len, 1], [0, -root.tick_gap - root.tick_len, 1, root.tick_len], [0, root.tick_gap + 1, 1, root.tick_len]]

        Mark {
            required property var modelData
            readonly property int casing: root.survey ? 1 : 0
            readonly property bool flat: modelData[2] > 1
            ink: root.survey ? Style.caret_color : root.ink
            x: root.cx + modelData[0] - casing
            y: root.cy + modelData[1] - casing
            width: (flat ? modelData[2] : 1) + 2 * casing
            height: (flat ? 1 : modelData[3]) + 2 * casing
        }
    }

    Rectangle {
        id: tag
        x: root.tag_left ? root.cx - root.half - 8 - width : root.cx + root.half + 8
        y: root.tag_below ? root.cy + root.half + 4 : root.tag_y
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
