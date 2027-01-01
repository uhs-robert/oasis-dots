import QtQuick
import qs.theme
import qs.ui.effects

// Slider: one groove holds every workspace and a filled thumb sits on the active one. On a switch its leading edge
// runs ahead and the trailing one follows, so it stretches across the cells between and then gathers.
SwitchingLook {
    id: root

    // Where each edge's run started; they differ only after a switch interrupted another.
    property real lead_from: 0
    property real trail_from: 0
    readonly property real lead: root.mix(root.lead_from, root.to_index, root.ease_out(Math.min(1, root.t * 1.6)))
    readonly property real trail: root.mix(root.trail_from, root.to_index, Math.pow(root.ease_out(Math.max(0, (root.t - 0.375) * 1.6)), 2))
    readonly property real thumb_start: root.at(root.layout.offsets, Math.min(root.lead, root.trail))
    readonly property real thumb_end: root.at(root.layout.ends, Math.max(root.lead, root.trail))
    readonly property int groove: root.thick - (root.vertical ? 4 : 6)

    function ease_out(v) {
        return 1 - Math.pow(1 - v, 3);
    }

    onRetargeted: next => {
        const lead = next.restart ? root.lead : root.lead_from;
        const trail = next.restart ? root.trail : root.trail_from;
        root.lead_from = Math.max(0, lead + next.shift);
        root.trail_from = Math.max(0, trail + next.shift);
    }

    Rectangle {
        readonly property rect spot: root.place(0, (root.thick - root.groove) / 2, root.length, root.groove)
        x: spot.x
        y: spot.y
        width: spot.width
        height: spot.height
        radius: root.groove / 2
        color: Theme.bg_mantle
        border.width: 1
        border.color: Qt.alpha(Theme.fg_muted, 0.7)
    }

    Rectangle {
        readonly property rect spot: root.place(root.thumb_start + 2, (root.thick - root.groove) / 2 + 2, root.thumb_end - root.thumb_start - 4, root.groove - 4)
        visible: root.to_index >= 0
        x: spot.x
        y: spot.y
        width: spot.width
        height: spot.height
        radius: (root.groove - 4) / 2
        color: root.marker_fill
    }

    delegate: SwitchingCell {
        id: cell

        readonly property real number_width: Math.max(7, number.implicitWidth)
        readonly property bool under: root.to_index >= 0 && cell.offset + cell.extent / 2 > root.thumb_start && cell.offset + cell.extent / 2 < root.thumb_end
        readonly property color ink: cell.under ? root.marker_ink : root.body_ink(cell)

        look: root
        extent: root.vertical
            ? root.number_line + (cell.count ? 7 + run.length + 9 : 10)
            : (cell.count ? 9 + cell.number_width + 4 + run.length + 9 : 18 + cell.number_width)

        Rectangle {
            readonly property rect spot: root.place(2, (root.thick - root.groove) / 2 + 2, cell.extent - 4, root.groove - 4)
            visible: cell.hovered && !cell.under
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: (root.groove - 4) / 2
            color: Qt.alpha(Theme.fg_core, 0.12)
        }

        // The tick between this cell and the one before it, out of the way of the thumb.
        Rectangle {
            readonly property rect spot: root.place(0, (root.thick - 10) / 2, 1, 10)
            visible: cell.index > 0 && !cell.under && root.near(cell.index - 1) < 0.5
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            color: Theme.fg_muted
        }

        CellNumber {
            id: number
            cell: cell
            max_width: root.vertical ? root.groove - 6 : 0
            x: root.vertical ? 0 : 9
            y: root.vertical ? 5 : 0
            width: root.vertical ? cell.width : cell.number_width
            height: root.vertical ? root.number_line : cell.height
            color: cell.ink
        }

        IconRun {
            id: run
            cell: cell
            more_color: cell.under ? root.marker_ink : root.body_ink(cell)
            x: root.vertical ? Math.round((cell.width - width) / 2) : 9 + cell.number_width + 4
            y: root.vertical ? 5 + root.number_line + 2 : Math.round((cell.height - height) / 2)
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? cell.width - width - 2 : cell.width - 9
            y: 2
        }
    }
}
