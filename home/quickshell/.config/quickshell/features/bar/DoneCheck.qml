import QtQuick
import QtQuick.Shapes
import qs.theme

// DonePulse's check morph: the glyph shrinks away, a disc pops in its place, a check draws across it, and the glyph returns.
Item {
    id: root

    required property var pulse

    // Milliseconds on the full pass's timeline, which the nudge plays faster.
    readonly property real t: root.pulse.elapsed * 1200 / root.pulse.duration
    // The divisor leaves room for the pop's overshoot.
    readonly property real size: Math.min(root.pulse.glyph_size + 1, Math.floor((2 * Math.min(root.pulse.side, root.pulse.room) - 1) / 1.1))
    readonly property real away: root.part(0, 220)
    readonly property real back: root.part(940, 260)
    readonly property real gone: root.part(900, 140)
    readonly property real stroke: root.part(330, 250)

    function part(start, length) {
        return Math.max(0, Math.min(1, (root.t - start) / length));
    }

    Text {
        x: -width / 2
        y: -height / 2
        text: root.pulse.glyph
        color: root.pulse.color
        font.family: root.pulse.font_family
        font.pixelSize: root.pulse.glyph_size
        style: Style.bar_text_style
        styleColor: Style.bar_glow_color
        scale: root.back > 0 ? 0.4 + 0.6 * root.pulse.out_quad(root.back) : 1 - 0.7 * root.away
        opacity: root.back > 0 ? root.back : 1 - root.away
    }

    Rectangle {
        id: disc
        readonly property real p: root.part(120, 240)
        visible: disc.p > 0 && root.gone < 1
        x: -width / 2
        y: -height / 2
        width: root.size
        height: root.size
        radius: width / 2
        scale: root.gone > 0 ? 1 - 0.6 * root.gone : 0.35 + 0.65 * (root.pulse.nudge ? root.pulse.out_quad(disc.p) : root.pulse.out_back(disc.p))
        opacity: Math.min(1, disc.p * 2.5) * (1 - root.gone)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(root.pulse.color, 1.2) }
            GradientStop { position: 1; color: Qt.darker(root.pulse.color, 1.12) }
        }

        Shape {
            anchors.fill: parent
            visible: root.stroke > 0
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: Math.max(1.8, root.size * 0.13)
                strokeColor: Style.pal.bg_crust
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                PathPolyline {
                    // The short leg takes the first third of the draw, the long one the rest.
                    path: {
                        const s = root.size;
                        const a = Qt.point(s * 0.27, s * 0.51);
                        const b = Qt.point(s * 0.43, s * 0.67);
                        const c = Qt.point(s * 0.74, s * 0.34);
                        const mix = (from, to, p) => Qt.point(from.x + (to.x - from.x) * p, from.y + (to.y - from.y) * p);
                        const p = root.stroke;
                        return p < 1 / 3 ? [a, mix(a, b, p * 3)] : [a, b, mix(b, c, (p - 1 / 3) * 1.5)];
                    }
                }
            }
        }
    }
}
