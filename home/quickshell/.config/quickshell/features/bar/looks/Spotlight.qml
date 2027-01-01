import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.effects

// Spotlight: nothing is boxed. A lamp on the bar's top edge (its outer edge in a column) throws a cone of light over
// the active group and swings to the next.
SwitchingLook {
    id: root

    gap: root.vertical ? 11 : 12
    // The cone is wider than its group.
    pad: 6

    readonly property real beam_mid: root.marker_start + root.marker_length / 2
    readonly property real beam_half: root.marker_length / 2 + 6
    // The cone's outline: (along, across) from the lamp's ends to the far edge's.
    readonly property var cone: [[-0.55, 1], [0.55, 1], [1, root.thick], [-1, root.thick]]

    function corner(index) {
        const along = root.beam_mid + root.beam_half * root.cone[index][0];
        const across = root.across(root.cone[index][1], 0);
        return root.vertical ? Qt.point(across, along) : Qt.point(along, across);
    }

    Shape {
        visible: root.to_index >= 0
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                x1: root.vertical ? root.across(0, 0) : 0
                y1: 0
                x2: root.vertical ? root.across(root.thick, 0) : 0
                y2: root.vertical ? 0 : root.thick
                GradientStop { position: 0; color: Qt.alpha(Theme.theme_primary, 0.7 * root.marker_strength) }
                GradientStop { position: 1; color: Qt.alpha(Theme.theme_primary, 0.12 * root.marker_strength) }
            }
            startX: root.corner(0).x
            startY: root.corner(0).y
            PathLine { x: root.corner(1).x; y: root.corner(1).y }
            PathLine { x: root.corner(2).x; y: root.corner(2).y }
            PathLine { x: root.corner(3).x; y: root.corner(3).y }
            PathLine { x: root.corner(0).x; y: root.corner(0).y }
        }
    }

    Rectangle {
        readonly property rect spot: root.place(root.beam_mid - root.beam_half * 0.55 - 1, root.vertical ? -1 : 0, root.beam_half * 1.1 + 2, 2)
        visible: root.to_index >= 0
        x: spot.x
        y: spot.y
        width: spot.width
        height: spot.height
        radius: 1
        color: root.marker_fill
    }

    delegate: SwitchingCell {
        id: cell

        look: root
        extent: Math.max(root.vertical ? root.number_line : Math.max(12, number.implicitWidth), run.length)

        Rectangle {
            readonly property rect spot: root.place(1, root.vertical ? 11 : 2, cell.extent - 2, root.vertical ? root.thick - 12 : root.thick - 4)
            visible: cell.hovered && cell.near < 0.5
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 4
            color: Qt.alpha(Style.bar_fg, 0.12)
        }

        IconRun {
            id: run
            cell: cell
            x: root.vertical ? root.across(11, root.glyph) : Math.round((cell.width - width) / 2)
            y: root.vertical ? 0 : 2
        }

        Rectangle {
            readonly property rect spot: root.place(root.vertical ? 4 : (cell.extent - 4) / 2, root.vertical ? 18 : 9, 4, 4)
            visible: !cell.count
            x: spot.x
            y: spot.y
            width: 4
            height: 4
            radius: 2
            color: Qt.alpha(Style.bar_fg, 0.5)
        }

        CellNumber {
            id: number
            cell: cell
            max_width: root.vertical ? 10 : 0
            x: root.vertical ? root.across(0, width) : Math.round((cell.width - width) / 2)
            y: root.vertical ? 0 : root.thick - height + 1
            width: root.vertical ? 10 : implicitWidth
            height: root.vertical ? Math.min(root.glyph, cell.extent) : implicitHeight
            color: cell.near > 0.5 && !cell.attention ? Theme.fg_strong : root.bar_ink(cell)
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? root.across(root.thick - 4, width) : cell.width - width + 4
            y: root.vertical ? -3 : 0
        }
    }
}
