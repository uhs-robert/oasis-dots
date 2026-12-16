import QtQuick
import qs.ui.gauges
import qs.theme

// Gameboy's grid_gauge art: DexStatBar's segments, the last lit one brightest. On an inverse-filled picked tile (light fill) the
// segments flip to the dark shade, since the stat bar's own light shades vanish against it.
Item {
    id: root

    property var gauge: null

    readonly property bool inverse: root.gauge && root.gauge.on_selection && Style.selection_inverse
    readonly property int count: Math.max(6, Math.floor(root.width / 6))
    readonly property real v: root.gauge ? Math.max(0, Math.min(1, root.gauge.value)) : 0
    readonly property int marker: Math.round(root.v * root.count) - 1

    SegBar {
        anchors.fill: parent
        count: root.count
        last_lit: root.marker - 1
        on_color: root.inverse ? Style.selection_fg : Style.pixel_shades[2]
        off_color: root.inverse ? Qt.alpha(Style.selection_fg, 0.25) : Style.pixel_shades[1]
    }

    SegBar {
        anchors.fill: parent
        count: root.count
        first_lit: root.marker
        last_lit: root.marker
        on_color: root.inverse ? Style.selection_fg : Style.pixel_shades[3]
    }
}
