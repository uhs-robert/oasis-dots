pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.features.screenshot

// Modern's zoom pointer: a focus ring, a rounded square round the sampled square in the selection gradient, a light line inside it and a soft dark edge outside.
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
    // The ring's inner edge, far enough out that its rounded corners clear the square's.
    readonly property int half: Math.max(root.clear + 4, 12)
    readonly property real corner: Math.min(10, root.half * 0.6)
    readonly property real side: 2 * root.half + 1

    visible: Style.zoom_skin === "focusring" && root.shown && !root.target_mode

    // One band of the ring, from `inner` to `outer` px beyond the inner edge.
    component Band: Shape {
        id: band

        property real inner: 0
        property real outer: 1
        property color from: "white"
        property color to: band.from

        x: root.cx - root.half - band.outer
        y: root.cy - root.half - band.outer
        width: root.side + 2 * band.outer
        height: band.width
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillRule: ShapePath.OddEvenFill
            fillGradient: LinearGradient {
                x1: 0
                y1: 0
                x2: 0
                y2: band.height
                GradientStop { position: 0; color: band.from }
                GradientStop { position: 1; color: band.to }
            }

            PathRectangle {
                width: band.width
                height: band.height
                radius: root.corner + band.outer
            }

            PathRectangle {
                x: band.outer - band.inner
                y: band.outer - band.inner
                width: root.side + 2 * band.inner
                height: root.side + 2 * band.inner
                radius: root.corner + band.inner
            }
        }
    }

    Band {
        inner: 4
        outer: 6.5
        from: Qt.alpha(Theme.bg_crust, 0.6)
    }

    Band {
        inner: 1
        outer: 4.5
        from: Style.selection_shade
        to: Style.selection_bg
    }

    Band {
        inner: 0
        outer: 1.2
        from: Theme.fg_strong
    }
}
