import QtQuick
import qs.theme

// The Reticle style's one linear gauge, `value` (0-1) of the way along. Two modes: "ticks" is an outlined bar with a
// tick every 10% and a 55%-alpha fill ending in a solid edge; "blocks" is the memory-card row, `blocks` square cells,
// used ones tinted with a lighter edge, unused ones in bg_shadow.
// Blocks mode is square at its default size. A caller that sets a wider `width` gets wider cells, whole pixels each.
// Colors and counts are properties, so a caller can tint it (an alert reading passes `accent`) without Reticle tokens.
// ps1's BlockGauge is not reused: it lives in features/weather (a layer above styles), fixes 15 rounded blocks and
// takes its colors from Style.
Item {
    id: root

    property real value: 0
    property string mode: "ticks"
    property color accent: Theme.theme_primary_light
    property color ink: Theme.fg_strong
    property int ticks: 10
    property int blocks: 15
    // Blocks mode: light the last used block like a selected save, for a reading that marks a point in a range.
    property bool mark_last: false

    readonly property real clamped: Math.max(0, Math.min(1, root.value))
    readonly property int used: root.mark_last ? Math.round(root.clamped * (root.blocks - 1)) + 1 : Math.round(root.clamped * root.blocks)

    readonly property int gap: Math.round(Style.px(2))
    readonly property int min_cell: Math.round(Style.px(3))

    implicitHeight: Math.round(Style.px(root.mode === "blocks" ? 11 : 12))
    implicitWidth: root.mode === "blocks" ? root.blocks * root.implicitHeight + root.gap * (root.blocks - 1) : Math.round(Style.px(120))

    Item {
        anchors.fill: parent
        visible: root.mode === "ticks"

        Rectangle {
            id: frame
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(root.ink, 0.4)
        }

        Repeater {
            model: Math.max(0, root.ticks - 1)

            Rectangle {
                required property int index
                x: Math.round(frame.width * (index + 1) / root.ticks)
                y: 1
                width: 1
                height: frame.height - 2
                color: Qt.alpha(root.ink, 0.4)
            }
        }

        Rectangle {
            id: fill
            // Inside the frame border; the solid edge is the fill's own last pixel column, so a 0 fill draws nothing.
            x: 1
            y: 1
            width: Math.round((frame.width - 2) * root.clamped)
            height: frame.height - 2
            visible: width > 0
            color: Qt.alpha(root.accent, 0.55)

            Rectangle {
                anchors.right: parent.right
                width: 1
                height: parent.height
                color: root.accent
            }
        }
    }

    Row {
        anchors.fill: parent
        visible: root.mode === "blocks"
        spacing: root.gap

        Repeater {
            model: root.blocks

            Rectangle {
                id: block
                required property int index
                readonly property bool is_used: block.index < root.used
                readonly property bool is_marked: root.mark_last && block.index === root.used - 1

                width: Math.max(root.min_cell, Math.floor((root.width - root.gap * (root.blocks - 1)) / root.blocks))
                height: root.height
                color: block.is_used ? Qt.alpha(root.accent, block.is_marked ? 1 : 0.7) : Qt.alpha(Theme.bg_shadow, 0.45)
                border.width: block.is_marked ? 2 : 1
                border.color: block.is_marked ? root.ink : block.is_used ? Qt.lighter(root.accent, 1.3) : Qt.alpha(Theme.fg_muted, 0.6)
            }
        }
    }
}
