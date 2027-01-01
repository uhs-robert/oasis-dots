import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.effects
import qs.ui.workspaces

// Sight rail: workspaces are numbered stops on a graduated rail, and an aiming sight brackets the focused one and
// slides between them. Geometry is in (along the bar, across it): the rail runs under a row and left of a column.
WorkspaceLook {
    id: root

    readonly property int thickness: root.vertical ? root.column_width : root.row_height
    readonly property int rail_at: root.vertical ? 3 : root.thickness - (root.thickness >= 34 ? 5 : 4)
    readonly property int box_start: root.vertical ? 7 : root.thickness >= 32 ? 3 : 1
    readonly property int box_size: root.vertical ? root.thickness - root.box_start : root.rail_at - (root.thickness >= 30 ? 4 : 3) - root.box_start
    glyph: Math.min(root.default_glyph, root.box_size - 3)
    readonly property int pad: root.vertical ? 3 : root.compact ? 4 : 6
    readonly property int number_size: Style.bar_font_size + 2
    readonly property color rail_ink: Qt.alpha(Style.text_muted, 0.9)

    // Each stop's place along the rail, worked out here rather than read off the delegates: those are rebuilt with
    // the list, and the sight would slide in from the start every time.
    readonly property var stops: {
        const out = [];
        let at = 3;
        for (const w of root.workspaces) {
            const k = root.host.windows_on(w).length;
            const number = root.vertical ? root.number_size + 2 : root.number_width(root.host.label_of(w));
            const length = root.pad * 2 + number + (k ? 2 + root.icons_length(k, root.glyph) : 0);
            out.push({ start: at, length: length, number: number, focused: root.host.is_focused(w), active: root.host.is_active(w), mark: root.host.mark_color(w) });
            at += length + (root.vertical ? 2 : 1);
        }
        return out;
    }
    readonly property real total: root.stops.length ? root.stops[root.stops.length - 1].start + root.stops[root.stops.length - 1].length + 3 : 6

    // The focused stop, else the one this monitor shows.
    readonly property int target_index: {
        const focused = root.stops.findIndex(s => s.focused);
        return focused >= 0 ? focused : root.stops.findIndex(s => s.active);
    }
    readonly property var target: root.target_index >= 0 ? root.stops[root.target_index] : null
    readonly property color sight_color: root.target && root.target.mark.a > 0 ? root.target.mark : Style.bar_fg
    readonly property real sight_alpha: root.target && root.target.focused ? 1 : 0.45
    property real sight_start: root.target ? root.target.start : 0
    property real sight_length: root.target ? root.target.length : 0
    Behavior on sight_start {
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }
    Behavior on sight_length {
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }

    implicitWidth: root.vertical ? root.thickness : Math.ceil(root.total)
    implicitHeight: root.vertical ? Math.ceil(root.total) : root.thickness

    function number_width(label) {
        // advanceWidth() is a method, so a binding re-measures on a font change only if it reads the font too.
        number_metrics.font;
        return Math.max(11, Math.ceil(number_metrics.advanceWidth(label)));
    }

    FontMetrics {
        id: number_metrics
        font.family: Style.font_family
        font.bold: true
        font.pixelSize: root.number_size
    }

    // A rectangle placed in rail coordinates.
    component RailRect: Rectangle {
        property real along: 0
        property real across: 0
        property real span: 0
        property real thick: 0

        x: root.vertical ? across : along
        y: root.vertical ? along : across
        width: root.vertical ? thick : span
        height: root.vertical ? span : thick
    }

    // Four corner brackets around a box, the shape of an aiming sight.
    component Brackets: Shape {
        id: brackets
        property color ink: Style.bar_fg
        property real weight: 1.6
        readonly property real arm: 5
        readonly property string corners: {
            const w = brackets.width, h = brackets.height, a = brackets.arm;
            return "M1 " + (a + 1) + "V1H" + (a + 1) + "M" + (w - a - 1) + " 1H" + (w - 1) + "V" + (a + 1) + "M" + (w - 1) + " " + (h - a - 1) + "V" + (h - 1) + "H" + (w - a - 1) + "M" + (a + 1) + " " + (h - 1) + "H1V" + (h - a - 1);
        }
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: brackets.weight
            strokeColor: brackets.ink
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            PathSvg { path: brackets.corners }
        }
    }

    RailRect {
        across: root.rail_at
        span: root.total
        thick: 1
        color: root.rail_ink
    }

    // Graduations towards the stops, a longer one every fifth.
    Repeater {
        model: Math.floor(root.total / 4)

        RailRect {
            required property int index
            along: 2 + index * 4
            across: root.vertical ? root.rail_at + 1 : root.rail_at - thick
            span: 1
            thick: index % 5 === 0 ? 3 : 1
            color: root.rail_ink
        }
    }

    RailRect {
        visible: !!root.target
        along: root.sight_start
        across: root.box_start
        span: root.sight_length
        thick: root.box_size
        color: Qt.alpha(root.sight_color, root.target && root.target.focused ? 0.1 : 0.04)
    }

    Brackets {
        visible: !!root.target
        x: root.vertical ? root.box_start : root.sight_start
        y: root.vertical ? root.sight_start : root.box_start
        width: root.vertical ? root.box_size : root.sight_length
        height: root.vertical ? root.sight_length : root.box_size
        ink: Qt.alpha(root.sight_color, root.sight_alpha)
    }

    // The sight's stem, from the box down to the rail.
    RailRect {
        visible: !!root.target
        along: Math.round(root.sight_start + root.sight_length / 2) - 1
        across: root.vertical ? root.rail_at - 2 : root.box_start + root.box_size
        span: 2
        thick: root.vertical ? root.box_start - across : root.rail_at + 3 - across
        color: Qt.alpha(root.sight_color, root.sight_alpha)
    }

    Repeater {
        model: root.workspaces

        WorkspaceSlot {
            id: stop
            required property int index
            readonly property var place: root.stops[stop.index] || { start: 0, length: 0, number: 0 }
            readonly property color ink: stop.special ? stop.mark : stop.focused ? Style.bar_fg : stop.count || stop.active ? Qt.alpha(Style.bar_fg, 0.85) : Style.text_muted

            look: root
            x: root.vertical ? 0 : stop.place.start
            y: root.vertical ? stop.place.start : 0
            width: root.vertical ? root.thickness : stop.place.length
            height: root.vertical ? stop.place.length : root.thickness
            icons.x: root.vertical ? root.box_start + Math.round((root.box_size - root.glyph) / 2) : root.pad + stop.place.number + 2
            icons.y: root.vertical ? root.pad + stop.place.number + 2 : root.box_start + Math.round((root.box_size - root.glyph) / 2)

            // Hover, and a shown workspace the sight is not on (one under an open special workspace).
            Brackets {
                visible: !stop.focused && (stop.hovered || (stop.active && stop.index !== root.target_index))
                x: root.vertical ? root.box_start : 0
                y: root.vertical ? 0 : root.box_start
                width: root.vertical ? root.box_size : stop.width
                height: root.vertical ? stop.height : root.box_size
                ink: Qt.alpha(Style.bar_fg, stop.hovered ? 0.6 : 0.4)
                weight: 1.2
            }

            Text {
                x: root.vertical ? root.box_start : root.pad
                y: root.vertical ? root.pad : root.box_start
                width: root.vertical ? root.box_size : stop.place.number
                height: root.vertical ? stop.place.number : root.box_size
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: stop.label
                color: stop.attention ? Theme.theme_label : stop.ink
                font.family: Style.font_family
                font.bold: true
                font.pixelSize: root.vertical ? Math.min(root.number_size, Math.floor(root.number_size * root.box_size / root.number_width(stop.label))) : root.number_size
            }

            // The stop's mark on the rail: a block when it has windows, a hollow one when it is empty.
            RailRect {
                visible: !stop.focused
                along: Math.round((stop.place.length - span) / 2)
                across: root.rail_at - 2
                span: 7
                thick: 4
                color: stop.attention ? Theme.theme_label : stop.count ? stop.ink : Style.bar_center_bg
                border.width: stop.count || stop.attention ? 0 : 1
                border.color: stop.ink
            }

            AttentionDot {
                z: 3
                visible: stop.attention
                x: stop.width - width
                y: root.vertical ? 0 : root.box_start
            }
        }
    }
}
