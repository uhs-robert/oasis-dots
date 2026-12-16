import QtQuick
import qs.theme
import "../Watch.js" as Watch

// Goldeneye's bt_nearby tile art: the dashed octagon with a scope crosshair in the reticle red at the left, as in the mock. `lead_room` makes the slot's text start clear of it.
GridOctagon {
    id: root

    readonly property real lead_room: 40

    Item {
        x: 12
        y: (root.h - height) / 2
        width: 28
        height: 28

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: Watch.reticle
        }

        Rectangle {
            x: 13
            y: 4
            width: 1
            height: 20
            color: Watch.reticle
        }

        Rectangle {
            x: 4
            y: 13
            width: 20
            height: 1
            color: Watch.reticle
        }
    }
}
