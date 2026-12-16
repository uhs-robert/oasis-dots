import QtQuick
import qs.theme
import qs.ui.gauges

// NES's grid_gauge art, one per tile kind as the console views draw them: hearts for the Output tile, the energy bar for Charge and Brightness, coins for a Bluetooth device, and the block meter for everything else.
Item {
    id: root

    property var gauge: null

    // GridGauge names what it reads (charge, output, bt_battery, cpu...).
    readonly property string kind: root.gauge ? root.gauge.kind : ""
    readonly property real level: root.gauge ? root.gauge.value : 0

    // Each art takes its own height and the Loader centres it, so an art taller than the gauge row (hearts) overflows into the tile's padding.
    Loader {
        anchors.verticalCenter: parent.verticalCenter
        width: root.width
        sourceComponent: root.kind === "output" ? hearts : root.kind === "charge" || root.kind === "brightness" ? energy : root.kind === "bt_battery" ? coins : blocks
    }

    Component {
        id: hearts
        HeartMeter {
            width: root.width
            height: Math.round(Style.px(12))
            value: root.level
        }
    }

    Component {
        id: energy
        EnergyBar {
            width: root.width
            height: Math.round(Style.px(12))
            value: root.level
            low_from: root.gauge && root.gauge.hot ? 1 : -1
        }
    }

    Component {
        id: coins
        CoinMeter {
            value: root.level
            size: root.height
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
