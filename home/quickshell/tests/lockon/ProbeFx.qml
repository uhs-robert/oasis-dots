import QtQuick

// Test-only open effect: the smallest item that follows the host's contract (progress and st, no clock of its own).
Item {
    property real progress: 0
    property var st
    property real inset: 0
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    property Item source_item: null
    property bool rises: false
    property real cut: 0
    property var square: null

    Rectangle {
        anchors.fill: parent
        opacity: 1 - parent.progress
    }
}
