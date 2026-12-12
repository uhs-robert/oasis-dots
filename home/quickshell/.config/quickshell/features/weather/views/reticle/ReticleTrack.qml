import QtQuick
import qs.theme
import "ReticleDetail.js" as Detail

// A 24-hour track of equal cells: the stretches in `segments` ([from, to] minutes after midnight) are lit in
// `accent`, and a one-cell marker with a taller bar shows `now_minutes` (negative for none). It takes plain numbers
// and imports only the theme, so it stays inside this folder instead of the shared Reticle widgets.
Item {
    id: root

    property var segments: []
    property real now_minutes: -1
    property int cells: 48
    property color accent: Style.pal.yellow

    readonly property var lit: Detail.lit_cells(root.segments, root.cells)
    readonly property int marker: Detail.marker_cell(root.now_minutes, root.cells)
    readonly property real cell_w: (root.width - 2) / root.cells

    implicitHeight: Math.round(Style.px(12))

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Theme.bg_shadow, 0.45)
        border.width: 1
        border.color: Qt.alpha(Theme.fg_muted, 0.6)
    }

    Repeater {
        model: root.cells

        Rectangle {
            required property int index
            x: 1 + index * root.cell_w
            y: 1
            width: Math.max(1, root.cell_w - (index === root.cells - 1 ? 0 : 1))
            height: root.height - 2
            visible: root.lit[index]
            color: Qt.alpha(root.accent, 0.75)
        }
    }

    // Every 3 hours a faint rule, so a block reads against the axis labels under the track.
    Repeater {
        model: 7

        Rectangle {
            required property int index
            x: Math.round(1 + (index + 1) * 3 / 24 * (root.width - 2))
            y: 1
            width: 1
            height: root.height - 2
            color: Qt.alpha(Style.text_fg, 0.25)
        }
    }

    Rectangle {
        visible: root.marker >= 0
        x: Math.round(1 + (root.marker + 0.5) * root.cell_w) - 1
        y: -2
        width: 3
        height: root.height + 4
        color: Style.pal.fg
    }
}
