import QtQuick
import QtQuick.Shapes
import qs.theme
import "PanelCuts.js" as Cuts

// A combat visor pane: glass fill, bottom corners cut with the bar islands' notched bracket, small top cuts when floating.
Shape {
    id: root

    property var st: Style.for_item(root)
    // 0 keeps the top corners square, for frames hung flush from an island.
    property real top_cut: 6
    // The corners that touch the bar stay square.
    property var square: Cuts.none
    property color border_color: root.st.frame_border_color
    property real border_width: Math.max(1, root.st.frame_border_width)

    readonly property var metrics: Cuts.visor_metrics(root.width, root.height, root.top_cut)
    readonly property real k: root.metrics.k
    readonly property real t: root.metrics.t
    readonly property real step_y: root.metrics.y

    visible: root.st.frame_visor
    preferredRendererType: Shape.CurveRenderer

    function outline(i) {
        return Cuts.visor(root.width, root.height, i, root.k, root.t, root.step_y, root.square).map(p => Qt.point(p[0], p[1]));
    }

    ShapePath {
        strokeWidth: -1
        fillColor: Qt.alpha(Theme.bg_crust, 0.94)
        PathPolyline { path: root.outline(0) }
    }

    ShapePath {
        strokeWidth: -1
        fillGradient: LinearGradient {
            x1: 0
            y1: 0
            x2: 0
            y2: root.height
            GradientStop { position: 0; color: Qt.alpha(Theme.ui_visual_bg, 0.55) }
            GradientStop { position: 1; color: Qt.alpha(Theme.ui_visual_bg, 0) }
        }
        PathPolyline { path: root.outline(0) }
    }

    ShapePath {
        strokeWidth: -1
        fillGradient: RadialGradient {
            centerX: root.width / 2
            centerY: root.height * 1.3
            focalX: root.width / 2
            focalY: root.height * 1.3
            centerRadius: Math.max(root.width * 0.5, root.height * 0.9)
            focalRadius: 0
            GradientStop { position: 0; color: Qt.alpha(Theme.theme_primary, 0.2) }
            GradientStop { position: 0.6; color: Qt.alpha(Theme.theme_primary, 0) }
        }
        PathPolyline { path: root.outline(0) }
    }

    ShapePath {
        strokeWidth: root.border_width
        strokeColor: root.border_color
        fillColor: "transparent"
        joinStyle: ShapePath.MiterJoin
        PathPolyline { path: root.outline(root.border_width / 2) }
    }

    // A tooth under each notch step, like the bar islands'.
    ShapePath {
        strokeWidth: -1
        fillColor: Qt.alpha(root.border_color, Math.min(1, root.border_color.a * 1.8))
        PathSvg {
            path: {
                const w = root.width, k = root.k, y = root.step_y;
                const tooth = (a, b) => "M " + a + " " + y + " L " + b + " " + y + " L " + b + " " + (y + 3) + " L " + a + " " + (y + 3) + " Z";
                return Cuts.visor_teeth(w, k, root.square).map(t => tooth(t[0], t[1])).join(" ");
            }
        }
    }
}
