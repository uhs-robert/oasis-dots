import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.effects
import "../../../styles/goldeneye/Watch.js" as Watch

// LCD cells: one chamfered watch-LCD cell per workspace, its seven-segment number first, its apps after (below it
// in a column). The focused cell's number is in inverse video, a shown one's on a half-lit plate.
WorkspaceLook {
    id: root

    readonly property int digit_size: Style.bar_font_size + 1
    readonly property int chamfer: 5
    readonly property int row_cell_height: Math.min(root.compact ? 22 : 24, root.bar_height - 2)
    readonly property int column_cell_width: Math.min(26, root.column_width)
    readonly property int column_plate_height: root.compact ? 15 : 17
    // Classic's fixed green washes out on a light bar, so its dark one takes over there. The themed ramp already
    // darkens with the palette, and its dim shade would be the fainter one.
    readonly property bool light: Style.bar_center_bg.hslLightness > 0.6 && Qt.colorEqual(Style.wk.lit, Watch.green)
    readonly property color lit: root.light ? Style.wk.dim : Style.wk.lit
    readonly property color unlit: root.light ? Qt.alpha(Style.wk.dim, 0.45) : Style.wk.dim

    implicitWidth: root.vertical ? root.column_cell_width : cells.implicitWidth + 4
    implicitHeight: root.vertical ? cells.implicitHeight + 4 : root.row_height

    Grid {
        id: cells
        anchors.centerIn: parent
        columns: root.vertical ? 1 : -1
        rows: root.vertical ? -1 : 1
        spacing: 3

        // Keyed, so a cell and its icons outlive a change to the list.
        Repeater {
            model: root.host.workspace_keys

            WorkspaceSlot {
                id: cell

                required property string ws_key

                readonly property bool inverse: cell.focused || cell.attention
                readonly property bool shown: cell.active && !cell.inverse
                // The colour the cell's outline and number wear.
                readonly property color ink: cell.attention ? Watch.red : cell.special ? cell.mark : cell.focused || cell.active || cell.count ? root.lit : root.unlit
                // The number's share of the cell: its left end in a row, its top in a column.
                readonly property real plate_width: root.vertical ? root.column_cell_width : Math.max(15, Math.ceil(digit_metrics.advanceWidth) + 5)
                readonly property real plate_height: root.vertical ? root.column_plate_height : root.row_cell_height
                readonly property int letter_size: cell.special ? root.digit_size - 1 : root.digit_size
                // Held inside the plate: two digits can be wider than a column's cell, and a larger font taller than it.
                // Sized here because Text's own fit modes left rebuilt cells with their digits low.
                readonly property int fitted_size: Math.min(cell.letter_size, cell.plate_height - 4, Math.floor(cell.letter_size * (cell.plate_width - 2) / Math.max(1, digit_metrics.advanceWidth)))

                look: root
                modelData: root.host.entry_of(cell.ws_key)
                width: root.vertical ? root.column_cell_width : cell.plate_width + (cell.count ? 3 + cell.icons_length + 6 : 0)
                height: !root.vertical ? root.row_cell_height : cell.plate_height + (cell.count ? 3 + cell.icons_length + 4 : 0)
                icons.x: root.vertical ? Math.round((cell.width - cell.glyph) / 2) : cell.plate_width + 3
                icons.y: root.vertical ? cell.plate_height + 3 : Math.round((cell.height - cell.glyph) / 2)

                function outline() {
                    const w = cell.width, h = cell.height, c = root.chamfer;
                    return "M" + c + " 0.5H" + (w - c) + "L" + (w - 0.5) + " " + c + "V" + (h - c) + "L" + (w - c) + " " + (h - 0.5) + "H" + c + "L0.5 " + (h - c) + "V" + c + "Z";
                }

                function plate() {
                    const w = cell.width, h = cell.height, c = root.chamfer;
                    if (!cell.count) return cell.outline();
                    if (root.vertical) return "M" + c + " 0.5H" + (w - c) + "L" + (w - 0.5) + " " + c + "V" + cell.plate_height + "H0.5V" + c + "Z";
                    return "M" + c + " 0.5H" + cell.plate_width + "V" + (h - 0.5) + "H" + c + "L0.5 " + (h - c) + "V" + c + "Z";
                }

                TextMetrics {
                    id: digit_metrics
                    text: cell.label
                    font.family: cell.special ? Watch.head_font : Watch.digit_font
                    font.bold: true
                    font.pixelSize: cell.letter_size
                }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: cell.focused ? 1.5 : 1
                        strokeColor: Qt.alpha(cell.ink, cell.inverse || cell.shown ? 1 : cell.hovered ? 0.9 : cell.count ? 0.45 : 0.3)
                        fillColor: Qt.alpha(cell.ink, cell.focused ? 0.2 : cell.hovered ? 0.14 : cell.attention ? 0.12 : cell.shown ? 0.1 : 0)
                        PathSvg { path: cell.outline() }
                    }

                    ShapePath {
                        strokeWidth: -1
                        fillColor: cell.inverse ? cell.ink : cell.shown ? Qt.alpha(cell.ink, 0.35) : "transparent"
                        PathSvg { path: cell.plate() }
                    }
                }

                // The unlit segments behind the digits.
                Text {
                    visible: !cell.special && !cell.inverse
                    x: digits.x
                    width: digits.width
                    height: digits.height
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: "8".repeat(cell.label.length)
                    color: Qt.alpha(root.lit, 0.1)
                    font: digits.font
                }

                Text {
                    id: digits
                    // DSEG7 sits a pixel left of centre; the theme's background stays opaque under a clear bar.
                    x: 2
                    width: cell.plate_width - 2
                    height: cell.count ? cell.plate_height : cell.height
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: cell.label
                    color: cell.inverse ? Theme.bg_core : cell.ink
                    // Seven segments draw an S as a 5, so a special workspace's letter is in the watch's text face.
                    font.family: digit_metrics.font.family
                    font.bold: true
                    font.pixelSize: cell.fitted_size
                }

                AttentionDot {
                    z: 3
                    visible: cell.attention
                    x: cell.width - width
                    y: 0
                }
            }
        }
    }
}
