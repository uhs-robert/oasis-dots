pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.theme

// DonePulse's LSP progress: the braille spinner of Neovim's progress messages turns where the glyph was, then snaps into a check.
// The dots are drawn, not typed, so a font without braille (or with wide braille) changes nothing.
Item {
    id: root

    required property var pulse

    readonly property int spin: root.pulse.nudge ? 320 : 560
    readonly property bool spinning: root.pulse.elapsed < root.spin
    // The spinner's ten frames, one bit per dot: bits 0-2 are the left column from the top, 3-5 the right.
    readonly property var frames: [0x0b, 0x19, 0x39, 0x38, 0x3c, 0x34, 0x26, 0x27, 0x07, 0x0f]
    readonly property int bits: root.frames[Math.floor(root.pulse.elapsed / 80) % root.frames.length]
    readonly property real reach: Math.min(root.pulse.glyph_size / 2 - 1, root.pulse.side - 1, root.pulse.room - 1)

    Repeater {
        model: 6

        Rectangle {
            required property int index
            visible: root.spinning && (root.bits & (1 << index)) !== 0
            x: (index < 3 ? -2.25 : 2.25) - width / 2
            y: (index % 3 - 1) * 4.25 - height / 2
            width: 2.5
            height: 2.5
            radius: 1.25
            color: Style.pal.secondary
            opacity: root.pulse.nudge ? 0.75 : 1
        }
    }

    Shape {
        visible: !root.spinning
        preferredRendererType: Shape.CurveRenderer
        scale: root.pulse.nudge ? 1 : 0.5 + 0.5 * root.pulse.out_back(root.pulse.phase(root.spin, 160))
        opacity: 1 - root.pulse.phase(root.pulse.duration - 100, 100)

        ShapePath {
            strokeWidth: 2
            strokeColor: root.pulse.color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            // Weighted to the left, clear of the count badge.
            startX: -root.reach * 0.85
            startY: root.reach * 0.05
            PathLine { x: -root.reach * 0.35; y: root.reach * 0.55 }
            PathLine { x: root.reach * 0.5; y: -root.reach * 0.3 }
        }
    }
}
