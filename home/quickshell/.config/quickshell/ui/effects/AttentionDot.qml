import QtQuick
import qs.theme

// The small corner dot of a workspace that wants attention: the theme's alert colour with a dark rim, so it stays
// readable on the colours a special workspace's entry wears (muted accent while hidden, secondary while open). Static, so it costs nothing on battery.
Rectangle {
    id: root

    property int size: 6

    width: root.size
    height: root.size
    radius: root.size / 2
    color: Theme.theme_label
    border.width: 1
    border.color: Qt.rgba(0.05, 0.05, 0.07, 0.9)
    antialiasing: true
    z: 5
}
