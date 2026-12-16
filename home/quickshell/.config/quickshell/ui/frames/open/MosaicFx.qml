import QtQuick

// A grid of tiles in the frame colour covers the body and shrinks away on a diagonal wave, so the content shows
// through a melting mosaic. Plain Rectangles, no shader: every tile reads the one progress value and its own row
// and column, so nothing runs a clock of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the tiles in the four corners take them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the tiles are plain fills and read no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the wave starts at the bottom row.
    property bool rises: false
    // Part of the host contract (an octagon frame's corner cut and square corners); this effect does not read them.
    property real cut: 0
    property var square: null

    readonly property int max_tiles: 220
    // 48 px tiles on a popup, 24 px on a short body such as the which-key. A large body gets bigger tiles to stay under the cap.
    readonly property real base_cell: area.height < 300 ? 24 : 48
    readonly property real cell: Math.max(base_cell, Math.sqrt(area.width * area.height / max_tiles))
    readonly property int cols: Math.max(1, Math.ceil(area.width / cell))
    readonly property int rows: Math.max(1, Math.ceil(area.height / cell))
    // The wave is wide: a tile spends 55 percent of the run shrinking, and the last tile starts at progress 1 - 0.55 / 1.55 or so.
    readonly property real wave: 0.55
    readonly property color tile_color: root.st ? root.st.frame_color : "black"

    function in_out_cubic(p) {
        return p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2;
    }

    // Scale of the tile at (row, col): 1 before the wave reaches it, 0 after. The delay d stays below 1, so
    // at progress 1 every tile is gone, and at progress 0 every delay is at least 0, so every tile is whole.
    function tile_scale(row, col) {
        const wave_row = root.rises ? root.rows - 1 - row : row;
        const d = col / root.cols * 0.35 + wave_row / root.rows * 0.65;
        const k = Math.max(0, Math.min(1, (root.progress * (1 + root.wave) - d) / root.wave));
        return 1 - root.in_out_cubic(k);
    }

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        Repeater {
            model: root.cols * root.rows

            Rectangle {
                id: tile
                required property int index
                readonly property int row: Math.floor(index / root.cols)
                readonly property int col: index % root.cols
                // Whole-pixel cell edges, so neighbouring tiles leave no seam and the last column and row end on the area's edge.
                readonly property real x0: Math.round(col * area.width / root.cols)
                readonly property real x1: Math.round((col + 1) * area.width / root.cols)
                readonly property real y0: Math.round(row * area.height / root.rows)
                readonly property real y1: Math.round((row + 1) * area.height / root.rows)
                readonly property real s: root.tile_scale(row, col)
                readonly property bool first_col: col === 0
                readonly property bool last_col: col === root.cols - 1
                readonly property bool first_row: row === 0
                readonly property bool last_row: row === root.rows - 1

                width: (x1 - x0) * s
                height: (y1 - y0) * s
                x: x0 + (x1 - x0 - width) / 2
                y: y0 + (y1 - y0 - height) / 2
                color: root.tile_color
                visible: s > 0
                topLeftRadius: first_row && first_col ? root.top_left_radius : 0
                topRightRadius: first_row && last_col ? root.top_right_radius : 0
                bottomLeftRadius: last_row && first_col ? root.bottom_left_radius : 0
                bottomRightRadius: last_row && last_col ? root.bottom_right_radius : 0
            }
        }
    }
}
