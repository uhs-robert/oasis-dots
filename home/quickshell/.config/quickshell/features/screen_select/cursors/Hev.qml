pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.frames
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
    readonly property int level: Screenshot.zoom_levels.indexOf(Screenshot.zoom) + 1
    // With no room above, or near the bottom edge where the loupe flips above, the tag goes beside the square: the loupe never reaches there.
    // The 100px overestimates the loupe's frame and gap, and a false positive only moves the tag early.
    readonly property bool tag_beside: root.cy - root.half - tag.height - 8 < 0 || root.cy + root.clear + Screenshot.lens_size + 100 > root.height

    visible: Style.zoom_skin === "hev" && root.shown && !root.target_mode

    CasedBrackets {
        x: root.cx - root.half - 1
        y: root.cy - root.half - 1
        width: root.half * 2 + 2
        height: width
        arm: root.arm
        ink: root.ink
        casing: Qt.alpha(Theme.bg_shadow, 0.85)
        cased: true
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
