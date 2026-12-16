import QtQuick
import qs.theme

// Reticle's grid_gauge art: its own Gauge (outlined ticks, or memory-card blocks) drawn from the GridGauge that loaded it.
Gauge {
    id: root

    property var gauge: null

    anchors.fill: parent
    value: root.gauge ? root.gauge.value : 0
    mode: root.gauge ? root.gauge.mode : "blocks"
    blocks: root.gauge ? root.gauge.blocks : 10
    ticks: root.gauge ? root.gauge.ticks : 10
    mark_last: root.gauge ? root.gauge.mark_last : false
    accent: root.gauge ? root.gauge.accent : Theme.theme_primary_light
    ink: root.gauge ? root.gauge.ink : Theme.fg_strong
}
