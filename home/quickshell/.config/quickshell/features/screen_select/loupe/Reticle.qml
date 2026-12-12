pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.frames
import qs.features.screen_select
import qs.features.screenshot

// Reticle loupe: the lens in a bracketed frame with an edge tick at each side, and a readout strip under it.
// The shared swatch row still samples the pixel (it is hidden, not removed), so Screenshot.pixel_hex stays live.
Item {
    id: root

    required property var loupe
    readonly property real gap: 38
    readonly property real flip_gap: root.loupe.gap
    readonly property bool own_readout: false
    readonly property real margin: 9
    readonly property color ink: Style.text_fg
    readonly property color ink_40: Qt.alpha(Style.text_fg, 0.4)
    readonly property color ink_22: Qt.alpha(Style.text_fg, 0.22)
    // Wide enough for the full readout at any font size; the lens centers in the extra room.
    implicitWidth: Math.max(root.loupe.view + root.margin * 2, readout.implicitWidth + 18)
    implicitHeight: root.margin + root.loupe.view + 8 + strip.height + 1

    Rectangle {
        anchors.fill: parent
        color: Style.frame_color
        border.width: 1
        border.color: root.ink_22
    }

    LoupeLens {
        id: lens
        loupe: root.loupe
        x: Math.round((root.width - lens.width) / 2)
        y: root.margin
        center_color: root.ink
    }

    CornerBrackets {
        anchors.fill: parent
        color: root.ink
        inset: 0
        arm: 9
        all_corners: true
    }

    Repeater {
        model: [[0.5, 0, 1, 5], [0.5, 1, 1, -5], [0, 0.5, 5, 1], [1, 0.5, -5, 1]]

        Rectangle {
            required property var modelData
            x: Math.round(root.width * modelData[0]) + (modelData[2] < 0 ? modelData[2] : 0)
            y: Math.round(root.height * modelData[1]) + (modelData[3] < 0 ? modelData[3] : 0)
            width: Math.abs(modelData[2])
            height: Math.abs(modelData[3])
            color: root.ink
        }
    }

    Item {
        id: strip
        x: 1
        y: root.margin + root.loupe.view + 8
        width: root.width - 2
        height: 1 + 7 + readout.implicitHeight + 8

        Rectangle {
            width: parent.width
            height: 1
            color: root.ink_22
        }

        RowLayout {
            id: readout
            x: 8
            y: 8
            width: parent.width - 16
            spacing: 8

            Text {
                visible: root.loupe.pixel_mode
                text: Screenshot.pixel_hex !== "" ? Screenshot.pixel_hex : "#------"
                color: root.ink
                font.family: Style.mono_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1.3
                font.capitalization: Font.AllUppercase
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: (root.loupe.pixel_mode ? "/ " : "") + Math.round(root.loupe.screen_x + root.loupe.at.x) + "," + Math.round(root.loupe.screen_y + root.loupe.at.y)
                color: root.loupe.pixel_mode ? root.ink_40 : root.ink
                font.family: Style.mono_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1.3
            }

            Text {
                text: root.loupe.zoom + "x"
                color: Style.text_accent
                font.family: Style.mono_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1.3
                font.capitalization: Font.AllUppercase
            }
        }
    }
}
