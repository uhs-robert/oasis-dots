pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.features.screenshot

// Neovim picker skin: a cursorline/cursorcolumn band pair through the point and a
// reverse-video block cursor, like moving the cursor in a Neovim buffer.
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
    // Offsets from the aim where each band stops and resumes; equal when nothing is cleared.
    readonly property int gap_from: -root.clear
    readonly property int gap_to: root.clear > 0 ? root.clear + 1 : 0

    visible: Style.picker_skin === "nvimfloat" && root.shown && !root.target_mode

    component Band: Rectangle {
        color: Qt.alpha(Theme.ui_cursor_line, 0.55)
    }

    Band {
        x: 0
        y: root.cy - 8
        width: Math.max(0, root.cx + root.gap_from)
        height: 16
    }

    Band {
        x: root.cx + root.gap_to
        y: root.cy - 8
        width: Math.max(0, root.width - x)
        height: 16
    }

    Band {
        x: root.cx - 4
        y: 0
        width: 8
        height: Math.max(0, root.cy + root.gap_from)
    }

    Band {
        x: root.cx - 4
        y: root.cy + root.gap_to
        width: 8
        height: Math.max(0, root.height - y)
    }

    Rectangle {
        visible: root.clear === 0
        x: root.cx - 4
        y: root.cy - 8
        width: 8
        height: 16
        color: Qt.alpha(Theme.fg_core, 0.85)
    }

    // In zoom the block is an outline round the sampled area, cased dark so it still shows over light content.
    Rectangle {
        visible: root.clear > 0
        x: root.cx - root.clear - border.width
        y: root.cy - root.clear - border.width
        width: 2 * (root.clear + border.width) + 1
        height: width
        color: "transparent"
        border.width: 4
        border.color: Qt.alpha(Theme.bg_shadow, 0.8)

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            color: "transparent"
            border.width: 2
            border.color: Qt.alpha(Theme.fg_core, 0.85)
        }
    }
}
