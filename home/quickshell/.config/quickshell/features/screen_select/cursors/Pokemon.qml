pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.effects
import qs.features.screenshot

// Game Boy party ▶ arrow pointing at the sampled pixel, tip a few px short of it, plus a tiny dot on the pixel.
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
    readonly property int gap: root.clear > 0 ? root.clear + 2 : 4
    // Zoom pushes the arrow out far enough to leave the screen, so there it points in from the right instead.
    readonly property bool flipped: root.clear > 0 && root.cx < root.gap + arrow.width

    visible: Style.picker_skin === "pokemon" && root.shown && !root.target_mode

    Item {
        id: arrow
        x: root.flipped ? root.cx + root.gap + 1 : root.cx - arrow.width - root.gap
        y: root.cy - arrow.height / 2
        width: sprite.width
        height: sprite.height
        transform: Scale {
            origin.x: arrow.width / 2
            xScale: root.flipped ? -1 : 1
        }

        // A 1px dark edge in zoom, without which the pale arrow vanishes over light content.
        Repeater {
            model: root.clear > 0 ? [[-1, 0], [1, 0], [0, -1], [0, 1]] : []

            PixelSprite {
                required property var modelData
                x: modelData[0]
                y: modelData[1]
                pixel: sprite.pixel
                rows: sprite.rows
                colors: [Theme.bg_shadow, Theme.bg_shadow, Theme.bg_shadow, Theme.bg_shadow]
            }
        }

        PixelSprite {
            id: sprite
            pixel: 3
            rows: ["3...", "33..", "333.", "3333", "333.", "33..", "3..."]
        }
    }

    Rectangle {
        visible: root.clear === 0
        x: root.cx - 1
        y: root.cy - 1
        width: 3
        height: 3
        color: Theme.bg_shadow
    }
}
