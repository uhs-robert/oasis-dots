import QtQuick
import qs.theme

// Reticle's vertical block stack: `blocks` square cells with no radius, the ones between `low` and `high` (0-1) lit,
// the top lit one drawn as the marked block. It is the Reticle twin of ps1's SaveStack, which rounds its cells and
// reads ps1 tokens, and it imports only the theme so a style folder stays below the features that feed it.
// `block_color` maps a block's place in the stack (0-1) to its color; unset, every lit block takes `accent`.
Item {
    id: root

    property real low: 0
    property real high: 0
    property int blocks: 15
    property color accent: Theme.theme_primary_light
    property color ink: Theme.fg_strong
    property bool selected: false
    property var block_color: null
    // A stack that reads a quantity (rain, UV) lights nothing at zero; a range (temperature) always lights a block.
    property bool zero_empty: false
    property int gap: Math.max(1, Math.round(Style.px(1.5)))
    // Cells never grow taller than this, so a tall column keeps small blocks and the stack sits at its foot.
    property real max_block_h: Style.px(14)

    readonly property real block_h: Math.max(2, Math.min(root.max_block_h, Math.floor((root.height - root.gap * (root.blocks - 1)) / root.blocks)))
    readonly property real stack_h: root.blocks * root.block_h + (root.blocks - 1) * root.gap
    readonly property int low_block: root.block_at(root.low)
    readonly property int high_block: Math.max(root.low_block, root.block_at(root.high))
    // Top edge of the highest lit block and bottom edge of the lowest, in this item's coordinates.
    readonly property real high_y: root.y_of(root.high_block)
    readonly property real low_bottom: root.y_of(root.low_block) + root.block_h

    function block_at(v) {
        return Math.round(Math.max(0, Math.min(1, v)) * (root.blocks - 1));
    }

    // Block 0 sits at the bottom of the stack, and the stack at the bottom of the item.
    function y_of(block) {
        return root.height - root.stack_h + (root.blocks - 1 - block) * (root.block_h + root.gap);
    }

    Repeater {
        model: root.blocks

        Rectangle {
            id: block
            required property int index
            readonly property bool is_used: !(root.zero_empty && root.high <= 0) && block.index >= root.low_block && block.index <= root.high_block
            readonly property bool is_marked: block.is_used && block.index === root.high_block
            readonly property color fill: root.block_color ? root.block_color(block.index / (root.blocks - 1)) : root.accent

            width: root.width
            height: root.block_h
            y: root.y_of(block.index)
            color: block.is_used ? Qt.alpha(block.fill, block.is_marked ? 1 : root.selected ? 0.8 : 0.55) : "transparent"
            border.width: 1
            border.color: block.is_marked ? root.ink : block.is_used ? Qt.lighter(block.fill, 1.3) : Qt.alpha(root.ink, 0.22)
        }
    }
}
