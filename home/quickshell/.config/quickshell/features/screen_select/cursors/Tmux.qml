pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.frames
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

    // Zoom turns it off: its pointer stays lit, with or without the loupe.
    property bool blink: true
    property bool blink_on: true

    onAtChanged: block_blink.show()

    Timer {
        id: block_blink
        interval: 1000
        repeat: true
        running: root.visible && root.blink
        onTriggered: root.blink_on = !root.blink_on

        function show() {
            root.blink_on = true;
            if (block_blink.running) block_blink.restart();
        }
    }

    Rectangle {
        visible: root.clear === 0 && root.blink_on
        x: root.cx - width / 2
        y: root.cy - height / 2
        width: 9
        height: 17
        color: Theme.fg_core
    }

    // In zoom the block is an outline round the sampled area.
    CasedOutline {
        visible: root.clear > 0
        x: root.cx - root.clear - border.width
        y: root.cy - root.clear - border.width
        width: 2 * (root.clear + border.width) + 1
        height: width
        ink: Theme.fg_core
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
