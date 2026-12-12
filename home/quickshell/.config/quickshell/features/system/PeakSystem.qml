import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme
import qs.features.popups.frames
import qs.styles.reticle.widgets as Peak

// Reticle's system view: CPU, RAM and Temp as reading tiles with block gauges, then the Open btop button. A view over
// SystemPopup's readings: `stats` is its list of { kind, label, value, unit, sub, gauge, hot }, built by the popup
// from SysStats so the numbers stay the same as the old rows show.
PeakSystemBody {
    id: root

    property var stats: []

    signal btop_requested()

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Repeater {
            model: root.stats

            Peak.ReadingTile {
                required property var modelData

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                label: modelData.label
                value: modelData.value
                unit: modelData.unit
                sub: modelData.sub
                gauge: modelData.gauge
                hot: modelData.hot
            }
        }
    }

    PeakSectionLabel {
        label: "Actions"
    }

    KeyedButton {
        // The popup's one action, so it is always the selected one.
        focused: true
        key: "b"
        label: "Open btop"
        onActivated: root.btop_requested()
    }
}
