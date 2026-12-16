import QtQuick
import qs.theme

// Neovim's grid_gauge art: the thin dashed bar of the lsp weather header, drawn from the GridGauge that loaded it.
Item {
    id: root

    property var gauge: null

    readonly property real dash: Math.round(Style.px(7))
    readonly property real gap: Math.max(1, Math.round(Style.px(2)))
    readonly property int count: Math.max(1, Math.floor((root.width + root.gap) / (root.dash + root.gap)))
    readonly property real level: root.gauge ? Math.max(0, Math.min(1, root.gauge.value)) : 0
    readonly property bool own_accent: root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light)
    readonly property color lit: root.gauge && root.gauge.hot ? Style.meter_hot : root.own_accent ? root.gauge.accent : Style.meter_on

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.gap

        Repeater {
            model: root.count

            Rectangle {
                required property int index

                width: root.dash
                height: Math.max(2, Style.meter_height)
                color: (index + 0.5) / root.count <= root.level ? root.lit : Style.meter_off
            }
        }
    }
}
