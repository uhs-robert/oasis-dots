import QtQuick
import qs.theme

// A socket of Ff7Materia with the halo round it, which is the ready glow or the alert's.
Item {
    id: root

    property color edge: Theme.fg_dim
    property color halo: "transparent"
    // How far the halo breathes out.
    property int swell: 0
    property real depth: 1

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3 - root.swell
        visible: root.halo.a > 0
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: root.halo
    }

    Rectangle {
        anchors.fill: parent
        opacity: root.depth
        radius: width / 2
        color: Theme.bg_crust
        border.width: 2
        border.color: root.edge

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(Theme.bg_shadow, 0.8)
        }
    }
}
