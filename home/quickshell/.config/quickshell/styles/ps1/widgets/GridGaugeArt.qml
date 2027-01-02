import QtQuick
import qs.theme
import qs.ui.gauges

// PS1's grid_gauge art, one per tile kind as the console views draw them: the VuMeter for the Output tile, the LifeBar's bar for Charge and a Bluetooth device, and the dithered block meter for everything else.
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
        sourceComponent: root.kind === "output" ? vu : root.kind === "charge" || root.kind === "bt_battery" ? life : blocks
    }

    Component {
        id: vu
        VuMeter {
            levels: [root.level]
            segment_count: 16
        }
    }

    // LifeBar's framed bar without its label row, which a tile already has: green, red under 10%.
    Component {
        id: life
        Rectangle {
            readonly property color fill: root.level < 0.1 ? Theme.red : Theme.green

            height: root.height
            color: Theme.bg_shadow
            border.width: 2
            border.color: Style.frame_border_color

            Rectangle {
                x: 3
                y: 3
                width: Math.max(0, (parent.width - 6) * Math.max(0, Math.min(1, root.level)))
                height: parent.height - 6
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.tint(fill, Qt.alpha(Theme.fg_strong, 0.35)) }
                    GradientStop { position: 0.5; color: fill }
                    GradientStop { position: 1; color: Qt.darker(fill, 1.4) }
                }
            }
        }
    }

    Component {
        id: blocks
        Meter {
            id: meter
            width: root.width
            implicitHeight: root.height
            value: root.level
            hot: root.gauge ? root.gauge.hot : false
            on_selection: root.gauge ? root.gauge.on_selection : false
            segment_count: root.gauge ? root.gauge.blocks : 10
            art_key: "grid_gauge_default"

            // The style's unlit fill is all but the card's own, so unlit blocks take an outline.
            Repeater {
                model: meter.segment_count

                Rectangle {
                    required property int index
                    visible: index >= Math.round(meter.value * meter.segment_count)
                    x: index * (meter.segment_width + meter.gap)
                    width: meter.segment_width
                    height: meter.implicitHeight
                    radius: Style.meter_radius
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha(Style.frame_border_color, 0.6)
                }
            }
        }
    }
}
