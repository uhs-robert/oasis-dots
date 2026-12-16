import QtQuick
import qs.theme
import "../Watch.js" as Watch

// Goldeneye's bt_device tile art: the octagon as a dossier card, with a file number from the slot's index and a tilted boxed stamp
// for the state word. The tile carries no popup data, so the stamp reads its state from the label ("Connected" or not).
GridOctagon {
    id: root

    readonly property bool active: root.tile !== null && /connected/i.test(root.tile.label)

    Text {
        x: root.w - width - 28
        y: 8
        text: "FILE " + String((root.tile ? root.tile.index : 0) + 1).padStart(2, "0")
        color: Style.text_muted
        font.family: Style.title_font_family
        font.pixelSize: Style.fs(-5)
    }

    Rectangle {
        x: root.w - width - 104
        y: 7
        rotation: -4
        width: stamp.implicitWidth + 10
        height: stamp.implicitHeight + 2
        color: "transparent"
        border.width: 1
        border.color: stamp.color

        Text {
            id: stamp
            anchors.centerIn: parent
            text: root.active ? "ACTIVE" : "STANDBY"
            color: root.active ? Watch.reticle : Style.text_muted
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: 2
        }
    }
}
