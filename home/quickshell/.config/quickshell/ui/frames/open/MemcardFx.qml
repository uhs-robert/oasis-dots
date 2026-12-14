import QtQuick

// PS1's open effect: the body is covered by save-slot blocks that light up in a diagonal wave from the top left and
// then resolve to the content. Plain Rectangles, no shader; the block size grows with the body to keep the count near max_blocks.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0

    readonly property int max_blocks: 220
    readonly property int min_cell: 24
    readonly property int cell: Math.max(root.min_cell, Math.ceil(Math.sqrt(root.width * root.height / root.max_blocks)))
    readonly property int cols: Math.ceil(root.width / root.cell)
    readonly property int rows: Math.ceil(root.height / root.cell)

    // Tuned against the 300 ms registry length: a block starts at a place on the diagonal plus a jitter and stays lit for lit_span.
    // Wave plus jitter plus lit_span add up to 1, so the last block resolves as the run ends.
    readonly property real wave_span: 0.72
    readonly property real jitter_span: 0.08
    readonly property real lit_span: 0.2

    clip: true

    // A stable scatter in 0..1 per block, so the wave is ragged the same way on every open.
    function jitter(cx: int, cy: int): real {
        let v = (cx * 374761393 + cy * 668265263) ^ 0x5bd1e995;
        v = (v ^ (v >>> 13)) * 1274126177;
        return ((v ^ (v >>> 16)) >>> 0) % 1000 / 1000;
    }

    Repeater {
        model: root.cols * root.rows

        Rectangle {
            required property int index
            readonly property int cx: index % root.cols
            readonly property int cy: Math.floor(index / root.cols)
            readonly property real begin: (cx + cy) / (root.cols + root.rows) * root.wave_span + root.jitter(cx, cy) * root.jitter_span
            readonly property bool lit: root.progress >= begin && root.progress < begin + root.lit_span

            x: cx * root.cell
            y: cy * root.cell
            width: root.cell
            height: root.cell
            visible: root.progress < begin + root.lit_span
            color: lit ? ((cx + cy) % 2 ? root.st.accent_color : Qt.darker(root.st.accent_color, 1.25)) : root.st.frame_color
            border.width: lit ? 3 : 0
            border.color: root.st.frame_shade
        }
    }
}
