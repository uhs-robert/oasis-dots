pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.styles.metroid.widgets
import "../../styles/metroid/widgets/Visor.js" as Visor

// The System menu's dials layout: CPU and RAM as dials, the temperature as a bar with its limit mark, and Open btop.
// A reading is null until its first sample; the temperature row is left out without a sensor.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property var cpu: null
    property var ram: null
    property var temp: null
    property string ram_sub: ""
    property bool has_temp: false
    property bool cpu_hot: false
    property bool ram_hot: false
    property bool temp_hot: false
    // Degrees, and also the end of the bar's 0-based scale in percent.
    property int temp_limit: 80

    signal btop_requested()

    implicitHeight: button.y + button.height

    Repeater {
        model: [
            { label: "CPU", value: root.cpu, hot: root.cpu_hot, sub: "" },
            { label: "RAM", value: root.ram, hot: root.ram_hot, sub: root.ram_sub }
        ]

        Item {
            id: reading
            required property var modelData
            required property int index
            readonly property bool sampled: reading.modelData.value !== null

            x: index * root.width / 2
            width: root.width / 2
            height: 98 * root.u

            VisorDial {
                x: (parent.width - width) / 2
                y: 50 * root.u - height / 2
                value: reading.sampled ? reading.modelData.value / 100 : 0
                hot: reading.modelData.hot
            }

            VisorText {
                anchors.horizontalCenter: parent.horizontalCenter
                size: 12
                tone: reading.modelData.hot ? "red" : "mid"
                tracking: 2
                baseline_at: 32 * root.u
                text: reading.modelData.label
            }

            VisorText {
                id: number
                x: parent.width / 2 - 5 * root.u - width / 2
                size: reading.sampled ? 26 : 18
                tone: !reading.sampled ? "soft" : reading.modelData.hot ? "red" : "text"
                digits: reading.sampled
                weight: 600
                baseline_at: 57 * root.u
                text: reading.sampled ? reading.modelData.value : "n/a"
            }

            VisorText {
                visible: reading.sampled
                // Clear of a three-digit number.
                x: Math.max(parent.width / 2 + 19 * root.u, number.x + number.width + 3 * root.u)
                size: 12.5
                tone: reading.modelData.hot ? "red" : "mid"
                baseline_at: 57 * root.u
                text: "%"
            }

            VisorText {
                anchors.horizontalCenter: parent.horizontalCenter
                size: 12
                tone: "soft"
                baseline_at: 94 * root.u
                text: reading.modelData.sub
            }
        }
    }

    Item {
        id: temp_row
        visible: root.has_temp
        y: 106 * root.u
        width: parent.width
        height: 38 * root.u

        VisorText {
            x: 2 * root.u
            size: 12
            tone: root.temp_hot ? "red" : "mid"
            tracking: 2
            baseline_at: 16 * root.u
            text: "TEMP"
        }

        VisorBar {
            id: temp_bar
            x: 52 * root.u
            y: 5 * root.u
            width: parent.width - 116 * root.u
            height: 13 * root.u
            cells: 20
            value: root.temp === null ? 0 : Math.min(1, root.temp / 100)
            hot: root.temp_hot
            mark: root.temp_limit / 100
        }

        VisorText {
            x: parent.width - width - 2 * root.u
            size: 16
            tone: root.temp === null ? "soft" : root.temp_hot ? "red" : "text"
            digits: root.temp !== null
            weight: 500
            baseline_at: 17 * root.u
            text: root.temp === null ? "n/a" : root.temp + " C"
        }

        VisorText {
            x: temp_bar.x
            size: 12
            tone: "soft"
            baseline_at: 36 * root.u
            text: "0"
        }

        VisorText {
            x: temp_bar.x + temp_bar.width * temp_bar.mark + root.u - width
            size: 12
            tone: root.temp_hot ? "red" : "red_soft"
            baseline_at: 36 * root.u
            text: "LIMIT " + root.temp_limit
        }

        VisorText {
            x: temp_bar.x + temp_bar.width - width - 2 * root.u
            size: 12
            tone: "soft"
            baseline_at: 36 * root.u
            text: "100"
        }
    }

    VisorButton {
        id: button
        y: (root.has_temp ? temp_row.y + temp_row.height : 98 * root.u) + 10 * root.u
        width: parent.width
        keys: ["Enter", "b"]
        label: "OPEN BTOP"
        strong: true
        onActivated: root.btop_requested()
    }
}
