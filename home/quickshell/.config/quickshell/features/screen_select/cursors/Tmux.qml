pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.features.screenshot

// tmux copy-mode cursor for the Terminal picker skin: a blinking 9x17 block
// over the point, and a top-right position/size tag in the status bar colors.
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
    readonly property bool dragging: Screenshot.sel_screen === root.screen_name && Screenshot.has_selection && Screenshot.phase === "select"
    readonly property string tag_text: root.dragging ? "[" + Math.round(Screenshot.sel_rect.width) + "x" + Math.round(Screenshot.sel_rect.height) + "]" : "[" + root.cy + "/" + root.cx + "]"

    visible: Style.picker_skin === "tmux" && root.shown && !root.target_mode

    onAtChanged: block_blink.show()

    Timer {
        id: block_blink
        interval: 1000
        repeat: true
        running: root.visible
        onTriggered: block.opacity = block.opacity > 0 ? 0 : 1

        function show() {
            block.opacity = 1;
            block_blink.restart();
        }
    }

    Rectangle {
        id: block
        // In zoom the block is an outline round the sampled area, cased dark so it still shows over light content.
        x: root.clear > 0 ? root.cx - root.clear - border.width : root.cx - width / 2
        y: root.clear > 0 ? root.cy - root.clear - border.width : root.cy - height / 2
        width: root.clear > 0 ? 2 * (root.clear + border.width) + 1 : 9
        height: root.clear > 0 ? width : 17
        color: root.clear > 0 ? "transparent" : Theme.fg_core
        border.width: root.clear > 0 ? 4 : 0
        border.color: Qt.alpha(Theme.bg_shadow, 0.8)

        Rectangle {
            visible: root.clear > 0
            anchors.fill: parent
            anchors.margins: 1
            color: "transparent"
            border.width: 2
            border.color: Theme.fg_core
        }
    }

    Rectangle {
        id: pos_tag
        // Swaps to the left corner when the cleared square reaches it.
        readonly property bool covered: root.clear > 0 && root.cx + root.clear >= root.width - 10 - pos_tag.width && root.cy - root.clear < pos_tag.y + pos_tag.height
        x: pos_tag.covered ? 10 : root.width - pos_tag.width - 10
        y: 30
        width: pos_text.implicitWidth + 12
        height: pos_text.implicitHeight + 4
        color: Theme.ui_match_bg

        Text {
            id: pos_text
            anchors.centerIn: parent
            text: root.tag_text
            color: Theme.bg_core
            font.family: Style.mono_font
            font.pixelSize: 13
        }
    }
}
