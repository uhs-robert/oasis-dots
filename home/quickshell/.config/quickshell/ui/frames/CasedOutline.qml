import QtQuick
import qs.theme

// A 2px outline between two 1px dark edges, so zoom mode's pointer still shows over light content.
Rectangle {
    id: root

    property color ink

    color: "transparent"
    border.width: 4
    border.color: Qt.alpha(Theme.bg_shadow, 0.8)

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        color: "transparent"
        border.width: 2
        border.color: root.ink
    }
}
