pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.features.screenshot

// Oasis's zoom pointer, a constellation: a star at each corner of the sampled square, linked along its edges as the bar links workspaces; the upper left one is the sand sparkle.
Item {
    id: root

    required property string screen_name
    required property point origin
    required property bool target_mode

    property point at: Screenshot.cursor_point
    property bool shown: Screenshot.phase === "select" && Screenshot.cursor_screen === root.screen_name
    readonly property int cx: Math.round(root.at.x)
    readonly property int cy: Math.round(root.at.y)
    // Half-size of the square round the aim that zoom mode magnifies, 0 for none; draw nothing inside it.
    property int clear: 0
    // The stars' distance from the aim on each axis; a sparkle's waist is narrow enough to clear the square's corner from there.
    // The floor keeps the stars and their links apart when the square is small.
    readonly property int half: Math.max(root.clear + 6, 24)
    readonly property color sand: Theme.theme_secondary
    readonly property color casing: Qt.alpha(Theme.bg_crust, 0.75)
    readonly property real big: 10
    readonly property real mid: 7.5
    readonly property real small: 6

    function sparkle(x, y, r) {
        const k = r * 0.18;
        const p = (px, py) => (x + px).toFixed(2) + " " + (y + py).toFixed(2);
        return "M" + p(0, -r) + "Q" + p(k, -k) + " " + p(r, 0) + "Q" + p(k, k) + " " + p(0, r) + "Q" + p(-k, k) + " " + p(-r, 0) + "Q" + p(-k, -k) + " " + p(0, -r) + "Z";
    }
    function circle(x, y, r) {
        return "M" + (x - r) + " " + y + "a" + r + " " + r + " 0 1 0 " + 2 * r + " 0a" + r + " " + r + " 0 1 0 " + -2 * r + " 0";
    }
    function link(x0, y0, x1, y1) {
        return "M" + x0 + " " + y0 + "L" + x1 + " " + y1;
    }

    readonly property real h: root.half
    // Solid links join the lit stars; the two that reach the empty star are dashed.
    readonly property string solid_links: root.link(-root.h + root.big + 3, -root.h, root.h - root.small - 3, -root.h) + root.link(root.h, -root.h + root.small + 3, root.h, root.h - root.mid - 3)
    readonly property string dashed_links: root.link(root.h - root.mid - 3, root.h, -root.h + 6, root.h) + root.link(-root.h, root.h - 6, -root.h, -root.h + root.big + 3)

    visible: Style.zoom_skin === "constellation" && root.shown && !root.target_mode

    Shape {
        x: root.cx + 0.5
        y: root.cy + 0.5
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 4
            strokeColor: Qt.alpha(Theme.bg_crust, 0.6)
            fillColor: "transparent"
            PathSvg { path: root.solid_links + root.dashed_links }
        }

        ShapePath {
            strokeWidth: 2
            strokeColor: Theme.theme_primary_light
            fillColor: "transparent"
            PathSvg { path: root.solid_links }
        }

        ShapePath {
            strokeWidth: 2
            strokeColor: Theme.theme_primary_light
            fillColor: "transparent"
            strokeStyle: ShapePath.DashLine
            dashPattern: [2, 1.5]
            PathSvg { path: root.dashed_links }
        }

        ShapePath {
            strokeWidth: -1
            fillColor: Qt.alpha(root.sand, 0.16)
            PathSvg { path: root.circle(-root.h, -root.h, 12) }
        }

        ShapePath {
            strokeWidth: 1.5
            strokeColor: root.casing
            fillColor: root.sand
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.sparkle(-root.h, -root.h, root.big) }
        }

        ShapePath {
            strokeWidth: -1
            fillColor: Theme.fg_strong
            PathSvg { path: root.circle(-root.h, -root.h, 1.5) }
        }

        ShapePath {
            strokeWidth: 1.5
            strokeColor: root.casing
            fillColor: Theme.theme_primary_light
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.sparkle(root.h, -root.h, root.small) }
        }

        ShapePath {
            strokeWidth: 1.5
            strokeColor: root.casing
            fillColor: Theme.theme_secondary_strong
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.sparkle(root.h, root.h, root.mid) }
        }

        ShapePath {
            strokeWidth: 4
            strokeColor: root.casing
            fillColor: "transparent"
            PathSvg { path: root.circle(-root.h, root.h, 3) }
        }

        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.theme_primary_light
            fillColor: "transparent"
            PathSvg { path: root.circle(-root.h, root.h, 3) }
        }
    }
}
