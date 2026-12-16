import QtQuick
import qs.theme
import qs.ui.gauges

// SNES's grid_gauge art, one per tile kind as the console views draw them: the SnesGauge for the Output and Charge tiles and a Bluetooth device, and the block meter for Brightness, System and the rest.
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
        sourceComponent: root.kind === "output" || root.kind === "charge" || root.kind === "bt_battery" ? bar : blocks
    }

    Component {
        id: bar
        SnesGauge {
            value: root.level
            hot_from: root.gauge && root.gauge.hot ? 0 : 1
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
