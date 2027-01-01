pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.features.screenshot

// Half-Life's zoom pointer: HEV corner brackets round the sampled square and a VGUI tag above it with the zoom level on a leaning cell gauge.
Item {
    id: root

    required property string screen_name
    required property point origin
    required property bool target_mode

    property point at: Screenshot.cursor_point
    property bool shown: Screenshot.phase === "select" && Screenshot.cursor_screen === root.screen_name
    readonly property int cx: Math.round(root.at.x)
    readonly property int cy: Math.round(root.at.y)
    // Half-size of the square round the aim that zoom mode magnifies, 0 for none; draw nothing inside it.
    property int clear: 0
    readonly property int half: Math.max(root.clear + 3, 14)
    readonly property int arm: Math.max(7, Math.min(18, Math.round(root.half * 0.45)))
    readonly property color ink: Style.caret_color
    readonly property color casing: Qt.alpha(Theme.bg_shadow, 0.85)
    readonly property int level: Screenshot.zoom_levels.indexOf(Screenshot.zoom) + 1
    // With no room above, or near the bottom edge where the loupe flips above, the tag goes beside the square: the loupe never reaches there.
    // The 100px overestimates the loupe's frame and gap, and a false positive only moves the tag early.
    readonly property bool tag_beside: root.cy - root.half - tag.height - 8 < 0 || root.cy + root.clear + Screenshot.lens_size + 100 > root.height

    visible: Style.zoom_skin === "hev" && root.shown && !root.target_mode

    // Casings first, so no casing covers another bracket's ink where two arms meet.
    Repeater {
        model: [1, 0]

        Repeater {
            id: pass
            required property int modelData
            model: [[-1, -1], [1, -1], [-1, 1], [1, 1]]

            Item {
                id: corner
                required property var modelData
                readonly property int sx: corner.modelData[0]
                readonly property int sy: corner.modelData[1]
                readonly property int px: root.cx + corner.sx * root.half
                readonly property int py: root.cy + corner.sy * root.half
                readonly property int grow: pass.modelData

                Rectangle {
                    x: (corner.sx < 0 ? corner.px - 1 : corner.px - root.arm + 1) - corner.grow
                    y: corner.py - 1 - corner.grow
                    width: root.arm + 2 * corner.grow
                    height: 2 + 2 * corner.grow
                    color: corner.grow ? root.casing : root.ink
                }

                Rectangle {
                    x: corner.px - 1 - corner.grow
                    y: (corner.sy < 0 ? corner.py - 1 : corner.py - root.arm + 1) - corner.grow
                    width: 2 + 2 * corner.grow
                    height: root.arm + 2 * corner.grow
                    color: corner.grow ? root.casing : root.ink
                }
            }
        }
    }

    Rectangle {
        id: tag
        readonly property int left_of_square: root.cx - root.half - 8 - tag.width
        x: !root.tag_beside ? Math.max(0, Math.min(root.width - tag.width, root.cx - root.half - 1)) : tag.left_of_square >= 0 ? tag.left_of_square : root.cx + root.half + 8
        y: root.tag_beside ? Math.max(0, Math.min(root.height - tag.height, root.cy - root.half - 1)) : root.cy - root.half - tag.height - 8
        width: tag_row.implicitWidth + 16
        height: 22
        color: Style.frame_color
        border.width: 1
        border.color: Style.frame_border_color

        Rectangle {
            width: 2
            height: parent.height
            color: root.ink
        }

        Row {
            id: tag_row
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "ZOOM"
                color: Style.text_muted
                font.family: Style.font_family
                font.pixelSize: 11
                font.bold: true
                font.letterSpacing: 2
            }

            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: Screenshot.zoom_levels.length * 8 + 5
                height: 10

                Repeater {
                    model: Screenshot.zoom_levels.length

                    Rectangle {
                        required property int index
                        readonly property bool lit: index < root.level
                        x: index * 8
                        width: 6
                        height: 10
                        antialiasing: true
                        color: lit ? Theme.theme_secondary : Style.meter_off
                        border.width: lit ? 0 : 1
                        border.color: Style.hairline_dim
                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(1, -0.53, 0, 5.3, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                        }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Screenshot.zoom + "X"
                color: Theme.theme_secondary
                font.family: Style.number_font
                font.pixelSize: 13
                font.bold: true
            }
        }
    }
}
