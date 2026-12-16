import QtQuick
import qs.theme
import "../Watch.js" as Watch

// Goldeneye's bt_nearby tile art: the dashed octagon with a scope crosshair in the reticle red at the right edge, clear of the text.
GridOctagon {
    id: root

    Item {
        x: root.w - width - 12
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
