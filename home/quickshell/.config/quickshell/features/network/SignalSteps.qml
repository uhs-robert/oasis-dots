pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.styles.halflife.widgets as Halflife
import "Network.js" as Net

// The Wi-Fi signal meter, in the shape the style's signal_shape names.
Item {
    id: root

    property var st: Style.for_item(root)
    // 0 to 1.
    property real strength: 0
    property color on_color: root.st.meter_on
    property color off_color: root.st.meter_off
    // Height of the tallest step.
    property real size: Style.px(root.shape === "ticks" ? 13 : 11)
    readonly property string shape: root.st.signal_shape
    readonly property int steps: Net.signal_step_count
    readonly property int lit: Net.signal_steps(root.strength)
    readonly property real cell_width: Math.round(root.size * (root.shape === "cells" ? 0.5 : 0.32))

    implicitHeight: root.size
    implicitWidth: root.shape === "skew" ? Math.round(root.size * 2.6) : root.shape === "ticks" ? root.steps * 7 - 1 : root.steps * (root.cell_width + 2) - 2

    Loader {
        anchors.fill: parent
        active: root.shape === "skew"
        sourceComponent: Halflife.SkewBar {
            cells: root.steps
            value: root.lit / root.steps
            on_color: root.on_color
            off_color: "transparent"
            edge_color: Qt.alpha(root.on_color, 0.45)
        }
    }

    // Two ticks a step. Lit ones are thick, solid and rise; unlit ones are faint stubs, so the two never read alike.
    Loader {
        anchors.fill: parent
        active: root.shape === "ticks"
        sourceComponent: Item {
            Repeater {
                model: root.steps * 2

                Rectangle {
                    required property int index
                    readonly property int step: Math.floor(index / 2)
                    readonly property bool is_lit: step < root.lit
                    x: step * 7 + (index % 2) * 3
                    anchors.bottom: parent.bottom
                    width: is_lit ? 2 : 1
                    height: is_lit ? Math.round(root.size * (0.4 + 0.6 * (step + 1) / root.steps)) : Math.round(root.size * 0.25)
                    color: Qt.alpha(root.on_color, is_lit ? 1 : 0.4)
                }
            }
        }
    }

    // "cells" are equal blocks; "bars", the default, rise.
    Loader {
        anchors.fill: parent
        active: root.shape === "cells" || root.shape === "bars"
        sourceComponent: Row {
            spacing: 2

            Repeater {
                model: root.steps

                Item {
                    id: slot
                    required property int index
                    width: root.cell_width
                    height: root.size

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: root.shape === "cells" ? root.size : Math.round(root.size * (0.34 + 0.22 * slot.index))
                        radius: root.shape === "cells" ? 0 : Math.min(root.st.meter_radius, 1.5)
                        color: slot.index < root.lit ? root.on_color : root.off_color
                    }
                }
            }
        }
    }
}
