pragma ComponentBehavior: Bound
import QtQuick
import qs.theme

// DonePulse's [OK] stamp: a boot log's status field prints where the glyph was, dots fill it, and OK lands in reverse video.
// It is wider than the glyph, so it takes the whole slot (`stamp_x`, `stamp_w`) and the module hides the count meanwhile.
Item {
    id: root

    required property var pulse

    readonly property real span: root.pulse.slot ? root.pulse.slot.stamp_w : root.pulse.glyph_size + 10
    // Four equal cells, so a proportional bar font lines up like a terminal's.
    readonly property real advance: Math.max(metrics.advanceWidth("O"), metrics.advanceWidth("K")) / 100
    readonly property int size: Math.max(8, Math.min(Style.bar_font_size, Math.floor(Math.floor(root.span / 4) / root.advance)))
    readonly property int cell: Math.min(Math.floor(root.span / 4), Math.ceil(root.size * root.advance))
    readonly property real t: root.pulse.elapsed
    readonly property real ok_at: root.pulse.nudge ? 200 : 300
    readonly property bool ok: root.t >= root.ok_at
    readonly property bool reverse: root.ok && root.t < root.ok_at + (root.pulse.nudge ? 120 : 250)
    readonly property var chars: [
        "[",
        root.ok ? "O" : root.t >= root.ok_at * 0.45 ? "." : "",
        root.ok ? "K" : root.t >= root.ok_at * 0.7 ? "." : "",
        root.t >= 40 ? "]" : ""
    ]

    x: Math.round((root.pulse.slot ? root.pulse.slot.stamp_x : 0) - 2 * root.cell)
    opacity: root.pulse.nudge ? 0.8 : 1

    FontMetrics {
        id: metrics
        font.family: root.pulse.font_family
        font.pixelSize: 100
        font.bold: true
    }

    Rectangle {
        visible: root.reverse
        x: root.cell
        y: -Math.round(height / 2)
        width: 2 * root.cell
        height: root.size + 2
        color: root.pulse.color
    }

    Repeater {
        model: 4

        Text {
            required property int index
            readonly property bool bracket: index === 0 || index === 3
            x: index * root.cell
            y: -Math.round(height / 2)
            width: root.cell
            horizontalAlignment: Text.AlignHCenter
            text: root.chars[index]
            color: bracket ? Style.bar_fg : root.reverse ? Style.pal.bg_crust : root.pulse.color
            font.family: root.pulse.font_family
            font.pixelSize: root.size
            font.bold: true
        }
    }
}
