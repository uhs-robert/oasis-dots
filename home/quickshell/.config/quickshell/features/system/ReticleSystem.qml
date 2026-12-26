import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.features.bar
import qs.theme
import qs.features.popups.frames
import qs.styles.halflife.widgets
import qs.styles.reticle.widgets as Reticle

// Reticle's system view: CPU, RAM and Temp as reading tiles with block gauges, then the Open btop button. A view over
// SystemPopup's readings: `stats` is its list of { kind, label, value, unit, sub, gauge, hot, warn, icon }, built by the popup
// from SysStats so the numbers stay the same as the old rows show. `warning` is the suit's strip for a reading past its
// limit; empty draws none.
ReticleSystemBody {
    id: root

    property var stats: []
    property string warning: ""

    signal btop_requested()

    WeaponWarning {
        Layout.fillWidth: true
        visible: root.warning !== ""
        text: root.warning
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Repeater {
            model: root.stats

            Reticle.ReadingTile {
                id: reading
                in_grid: true
                required property var modelData
                required property int index

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                kind: modelData.kind
                label: modelData.label
                value: modelData.value
                unit: modelData.unit
                sub: modelData.sub
                gauge: modelData.gauge
                hot: modelData.hot
                warn: modelData.warn
                icon_art: Component {
                    BarIcon {
                        name: "system"
                        variant: reading.modelData.icon
                        glyph_size: Math.round(Style.px(27))
                    }
                }
                side: modelData.sub
                divided: index > 0
            }
        }
    }

    ReticleSectionLabel {
        in_grid: true
        label: "Actions"
    }

    KeyedButton {
        in_grid: true
        // The popup's one action, so it is always the selected one.
        focused: true
        key: "b"
        label: "Open btop"
        onActivated: root.btop_requested()
    }
}
