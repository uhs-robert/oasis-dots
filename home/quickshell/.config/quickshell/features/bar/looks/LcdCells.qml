import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.effects
import "../../../styles/goldeneye/Watch.js" as Watch

// LCD cells: one chamfered watch-LCD cell per workspace, its seven-segment number first, its apps after (below it
// in a column). The focused cell's number is in inverse video, a shown one's on a half-lit plate. It moves like a watch
// LCD: a cell coming on runs a lamp test, and what goes off ghosts away, since liquid crystal is slow to let go.
AnimatedLook {
    id: root

    readonly property int digit_size: Style.bar_font_size + 1
    readonly property int chamfer: 5
    // Between cells. It trails each cell inside its `extent`.
    readonly property int spacing: 3
    readonly property int row_cell_height: Math.min(root.compact ? 22 : 24, root.bar_height - 2)
    readonly property int column_cell_width: Math.min(26, root.column_width)
    readonly property int column_plate_height: root.compact ? 15 : 17
    // Classic's fixed green washes out on a light bar, so its dark one takes over there. The themed ramp already
    // darkens with the palette, and its dim shade would be the fainter one.
    readonly property bool light: Style.bar_center_bg.hslLightness > 0.6 && Qt.colorEqual(Style.wk.lit, Watch.green)
    readonly property color lit: root.light ? Style.wk.dim : Style.wk.lit
    readonly property color unlit: root.light ? Qt.alpha(Style.wk.dim, 0.45) : Style.wk.dim

    function unit(value) {
        return Math.max(0, Math.min(1, value));
    }

    thick: root.vertical ? root.column_cell_width : root.row_cell_height
    glyph: root.compact ? 13 : 15
    icon_gap: 3
    pad: 2
    implicitWidth: root.vertical ? root.thick : root.length - root.spacing + 2 * root.pad
    implicitHeight: root.vertical ? root.length - root.spacing + 2 * root.pad : root.row_height

    cell_ms: 440
    icon_ms: 260
    room_ms: 110
    room_easing: Easing.Linear
    // A closing icon keeps its place while it ghosts out.
    room_hold: 0.02
    // The lamp test, and the ghost of a plate switched off.
    gain_ms: 70
    loss_ms: 260

    delegate: AnimatedCell {
        id: cell

        readonly property bool inverse: cell.focused || (cell.attention && cell.blink_on)
        readonly property bool half_lit: cell.active && !cell.focused && !cell.attention
        // The colour the cell's outline and number wear.
        readonly property color ink: cell.attention ? Watch.red : cell.special ? cell.mark : cell.focused || cell.active || !cell.empty ? root.lit : root.unlit
        // What is left of a focus plate that has been switched off.
        readonly property real ghost: cell.focused ? 0 : Math.pow(1 - cell.lost, 2)
        // The alarm blink's phase.
        property bool blink_on: true
        // A workspace that appears: the row opens, the cell switches on with a lamp test, then its apps darken in.
        // One that goes ghosts out whole, then the row closes.
        readonly property real opened: root.unit(cell.present / (cell.leaving ? 0.3 : 0.2))
        readonly property real switched_on: cell.leaving ? root.unit((cell.present - 0.3) / 0.7) : cell.present > 0.2 ? 1 : 0
        readonly property real apps_in: cell.leaving ? 1 : root.unit((cell.present - 0.45) / 0.5)
        readonly property bool lamp_test: !cell.special && (cell.gained < 1 || (!cell.leaving && cell.present > 0.2 && cell.present < 0.45))
        // The number's share of the cell: its left end in a row, its top in a column.
        readonly property real plate_width: root.vertical ? root.column_cell_width : Math.max(15, Math.ceil(digit_metrics.advanceWidth) + 5)
        readonly property real plate_height: root.vertical ? root.column_plate_height : root.row_cell_height
        readonly property int letter_size: cell.special ? root.digit_size - 1 : root.digit_size
        // Held inside the plate: two digits can be wider than a column's cell, and a larger font taller than it.
        // Sized here because Text's own fit modes left rebuilt cells with their digits low.
        readonly property int fitted_size: Math.min(cell.letter_size, cell.plate_height - 4, Math.floor(cell.letter_size * (cell.plate_width - 2) / Math.max(1, digit_metrics.advanceWidth)))
        // The room around the apps, which opens and closes with the first of them.
        readonly property real apps_room: icons.length > 0 ? icons.length + (root.vertical ? 7 : 9) * root.unit(icons.length / root.glyph) : 0
        readonly property real body_width: root.vertical ? root.column_cell_width : cell.plate_width + cell.apps_room
        readonly property real body_height: root.vertical ? cell.plate_height + cell.apps_room : root.row_cell_height

        look: root
        extent: Math.round(((root.vertical ? cell.body_height : cell.body_width) + root.spacing) * cell.opened)
        body: root.place(0, -cell.reach, root.vertical ? cell.body_height : cell.body_width, root.thick + 2 * cell.reach)

        function outline() {
            const w = cell.body_width, h = cell.body_height, c = root.chamfer;
            return "M" + c + " 0.5H" + (w - c) + "L" + (w - 0.5) + " " + c + "V" + (h - c) + "L" + (w - c) + " " + (h - 0.5) + "H" + c + "L0.5 " + (h - c) + "V" + c + "Z";
        }

        function plate() {
            const w = cell.body_width, h = cell.body_height, c = root.chamfer;
            if (cell.empty) return cell.outline();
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

        Timer {
            running: cell.alert_live
            interval: 500
            repeat: true
            onTriggered: cell.blink_on = !cell.blink_on
            onRunningChanged: cell.blink_on = true
        }

        // Keeps the drawing inside the room while it opens and closes. Not the cell, whose click area a clip would cut.
        Item {
            width: cell.width
            height: cell.height
            clip: cell.present < 1

            Item {
                width: cell.body_width
                height: cell.body_height
                opacity: cell.switched_on

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        readonly property real rest: cell.inverse || cell.half_lit ? 1 : cell.hovered ? 0.9 : cell.empty ? 0.3 : 0.45
                        strokeWidth: cell.focused ? 1.5 : 1
                        strokeColor: Qt.alpha(cell.ink, rest + (1 - rest) * cell.ghost)
                        fillColor: Qt.alpha(cell.ink, Math.max(cell.focused ? 0.2 : cell.hovered ? 0.14 : cell.attention ? 0.12 : cell.half_lit ? 0.1 : 0, 0.2 * cell.ghost))
                        PathSvg { path: cell.outline() }
                    }

                    ShapePath {
                        strokeWidth: -1
                        fillColor: cell.inverse ? cell.ink : Qt.alpha(cell.ink, Math.max(cell.half_lit ? 0.35 : 0, cell.ghost))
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
                    height: cell.empty ? cell.body_height : cell.plate_height
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: cell.lamp_test ? "8".repeat(cell.label.length) : cell.label
                    color: cell.inverse ? Theme.bg_core : cell.ink
                    // Seven segments draw an S as a 5, so a special workspace's letter is in the watch's text face.
                    font.family: digit_metrics.font.family
                    font.bold: true
                    font.pixelSize: cell.fitted_size
                }

                AttentionDot {
                    visible: cell.attention
                    x: cell.body_width - width
                    y: 0
                }
            }
        }

        AnimatedIcons {
            id: icons
            cell: cell
            x: root.vertical ? Math.round((cell.body_width - root.glyph) / 2) : cell.plate_width + 3
            y: root.vertical ? cell.plate_height + 3 : Math.round((cell.body_height - root.glyph) / 2)
            opacity: cell.switched_on
            more_room: root.vertical ? 14 : 19
            more.width: root.vertical ? root.glyph : 16
            more.height: root.vertical ? 11 : root.glyph
            more.opacity: icons.more_on ? cell.apps_in : 0
            more.color: Qt.alpha(cell.ink, 0.85)
            more.font.family: Watch.head_font
            more.font.bold: true
            more.font.pixelSize: 9

            delegate: AnimatedIcon {
                id: app
                run: icons

                readonly property real shown_part: Math.min(app.present, cell.apps_in)
                // In: three contrast steps. Out: a slow, even fade.
                readonly property real contrast: app.leaving ? app.shown_part * app.shown_part : app.shown_part < 0.3 ? 0.25 : app.shown_part < 0.65 ? 0.55 : 1

                // Appears once its room is two thirds open.
                art.opacity: app.contrast * root.unit(app.room * 3 - 2)
                icon.icon_opacity: cell.focused || cell.active ? 1 : 0.75
            }
        }
    }
}
