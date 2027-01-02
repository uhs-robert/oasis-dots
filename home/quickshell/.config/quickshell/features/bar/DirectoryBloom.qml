import QtQuick
import QtQuick.Effects
import qs.theme
import "Effects.js" as Effects

// The PS2 directory change: the light that swells over the label's text and fades, as the PS2 workspace block
// blooms. The label itself fades in underneath.
Item {
    id: root

    required property var host
    readonly property bool replaces_label: false
    readonly property real since: root.host.progress * 430
    readonly property real light: Effects.bloom(root.since)

    DirectoryLabel {
        host: root.host
        color: Theme.theme_primary
        opacity: root.light
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1
            blurMax: 20
            brightness: 0.5
            autoPaddingEnabled: true
        }
    }

    DirectoryLabel {
        host: root.host
        color: Qt.lighter(Theme.theme_primary, 1.5)
        opacity: root.light * 0.55 * Math.min(1, root.since / 130)
    }
}
