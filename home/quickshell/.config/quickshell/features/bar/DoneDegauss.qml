pragma ComponentBehavior: Bound
import QtQuick
import qs.theme

// DonePulse's degauss: the glyph thunks bright, wobbles in horizontal slices with red and blue fringes, then settles with a glow.
// Slices are clipped copies of the glyph, so no layer or shader is needed.
Item {
    id: root

    required property var pulse

    readonly property int slice_count: 6
    // 1 at the thunk, 0 once the picture is still.
    readonly property real shake: Math.pow(1 - root.pulse.phase(40, root.pulse.nudge ? 450 : 950), 1.4) * (root.pulse.elapsed < 40 ? 0 : root.pulse.nudge ? 0.6 : 1)
    readonly property real spare: Math.max(1, root.pulse.side - root.pulse.glyph_half)
    readonly property real wobble: Math.min(3, root.spare * 0.6) * root.shake
    readonly property real split: Math.min(3, root.spare * 0.6) * root.shake
    readonly property bool thunk: root.pulse.elapsed >= 40 && root.pulse.elapsed < (root.pulse.nudge ? 110 : 180)

    TextMetrics {
        id: metrics
        text: root.pulse.glyph
        font.family: root.pulse.font_family
        font.pixelSize: root.pulse.glyph_size
    }

    // The settling glow, gone again before the module's own glyph returns.
    Text {
        x: -width / 2
        y: -height / 2
        text: root.pulse.glyph
        color: "transparent"
        style: Text.Outline
        styleColor: Qt.alpha(root.pulse.color, 0.45)
        font: metrics.font
        scale: 1.08
        opacity: root.pulse.phase(500, 250) * (1 - root.pulse.phase(root.pulse.duration - 200, 200))
    }

    Repeater {
        // The fringes keep these colours in every palette: they are a picture tube's guns, not theme accents.
        model: [{ tint: "#ff4a4a", side: -1 }, { tint: "#3a8dff", side: 1 }, { tint: "", side: 0 }]

        Item {
            id: gun
            required property var modelData
            readonly property bool fringe: gun.modelData.side !== 0
            x: gun.modelData.side * root.split
            opacity: gun.fringe ? 0.8 * Math.min(1, root.shake * 5) : 1

            Repeater {
                model: root.slice_count

                Item {
                    id: slice
                    required property int index
                    readonly property real full: Math.ceil(metrics.height) + 2
                    readonly property int start: Math.round(slice.index * slice.full / root.slice_count)
                    readonly property real wide: 1 + 0.12 * root.shake * Math.cos(root.pulse.elapsed / 55)

                    x: -ink.width / 2 + root.wobble * Math.sin(root.pulse.elapsed / 38 + slice.index * 1.25)
                    y: -slice.full / 2 + slice.start
                    width: ink.width
                    height: Math.round((slice.index + 1) * slice.full / root.slice_count) - slice.start
                    clip: true
                    transform: Scale {
                        origin.x: ink.width / 2
                        xScale: slice.wide
                    }

                    Text {
                        id: ink
                        y: (slice.full - height) / 2 - slice.start
                        text: root.pulse.glyph
                        color: gun.fringe ? gun.modelData.tint : root.thunk ? Style.pal.fg_strong : root.pulse.color
                        font: metrics.font
                        style: gun.fringe ? Text.Normal : Style.bar_text_style
                        styleColor: Style.bar_glow_color
                    }
                }
            }
        }
    }

    Rectangle {
        visible: root.thunk
        x: -width / 2
        y: -1
        width: Math.round(2 * root.pulse.side - 1)
        height: 1.5
        color: Style.pal.fg_strong
        opacity: root.pulse.nudge ? 0.45 : 0.8
    }
}
