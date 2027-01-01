import QtQuick
import qs.theme

// Goldeneye's grid_tile_art: a small octagon (6 px cut corners) in place of the tile's box, filled when picked. An empty slot draws
// the same octagon dashed.
CutFrame {
    id: root

    property var tile: null

    w: root.tile ? root.tile.width : 0
    h: root.tile ? root.tile.height : 0
    line: root.tile ? root.tile.line_color : "transparent"
    fill: root.tile && root.tile.picked ? Style.selection_bg : "transparent"
    dashed: !!root.tile && root.tile.dashed
}
