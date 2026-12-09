import QtQuick
import Quickshell
import qs.styles.peak.widgets

// Visual harness for styles/peak/widgets/Gauge.qml, run by hand in a shadow (see the Gauge notes in the plan doc):
// copy it to the config root and start `qs -p <root>/gauge_sheet.qml`. One row per value, ticks then blocks.
FloatingWindow {
    id: win

    implicitWidth: 520
    implicitHeight: 40 + sheet.implicitHeight
    color: "#08111C"

    Column {
        id: sheet
        x: 20
        y: 20
        spacing: 14

        Repeater {
            model: [0, 0.5, 0.94, 1]

            Row {
                required property real modelData
                spacing: 20

                Gauge { width: 220; value: parent.modelData; mode: "ticks" }
                Gauge { width: 220; value: parent.modelData; mode: "blocks" }
            }
        }

        Row {
            spacing: 20
            Gauge { width: 220; value: 0.7; mode: "ticks"; accent: "#FFA0A0" }
            Gauge { width: 220; value: 0.5; mode: "blocks"; mark_last: true }
        }
    }
}
