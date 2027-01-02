import QtQuick
import QtQuick.Effects
import "Effects.js" as Effects

// The PS1 directory change: the new text dithers in through three densities, the way the workspace look's units
// dither away.
Item {
    id: root

    required property var host
    readonly property bool replaces_label: true
    readonly property int level: Math.min(2, Math.floor(root.host.progress * 3))

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
        }

        DirectoryLabel { host: root.host }
    }

    Item {
        id: mask
        visible: false
        anchors.fill: parent
        layer.enabled: true

        // One image per density, all loaded from the start: changing one image's source leaves the mask empty for a
        // frame, which blinks the label off between steps.
        Repeater {
            model: 3

            Image {
                required property int index
                anchors.fill: parent
                opacity: index === root.level ? 1 : 0
                fillMode: Image.Tile
                smooth: false
                source: Effects.dither_tile(4 * (index + 1))
            }
        }
    }
}
