import QtQuick
import qs.theme
import qs.ui.gauges

// PS2's grid_gauge art: the GlowBar of the System Configuration screen for every level, and the pill meter for the System tiles.
Item {
    id: root

    property var gauge: null

    // GridGauge names what it reads (charge, output, bt_battery, cpu...).
    readonly property string kind: root.gauge ? root.gauge.kind : ""
    readonly property real level: root.gauge ? root.gauge.value : 0

    // Each art takes its own height and the Loader centres it.
    Loader {
        anchors.verticalCenter: parent.verticalCenter
        width: root.width
        sourceComponent: ["charge", "brightness", "keyboard", "output", "input", "bt_battery"].indexOf(root.kind) >= 0 ? glow : blocks
    }

    Component {
        id: glow
        GlowBar {
            value: root.level
            color: root.gauge && root.gauge.hot ? Style.meter_hot : Theme.theme_primary_light
        }
    }

    Component {
        id: blocks
        Meter {
            width: root.width
            implicitHeight: root.height
            value: root.level
            hot: root.gauge ? root.gauge.hot : false
            on_selection: root.gauge ? root.gauge.on_selection : false
            segment_count: root.gauge ? root.gauge.blocks : 10
            art_key: "grid_gauge_default"
        }
    }
}
