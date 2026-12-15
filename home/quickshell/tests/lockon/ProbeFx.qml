import QtQuick

// Test-only open effect: the smallest item that follows the host's contract (progress and st, no clock of its own).
Item {
    property real progress: 0
    property var st
    property real inset: 0
    property real radius: 0
    property Item source_item: null

    Rectangle {
        anchors.fill: parent
        opacity: 1 - parent.progress
    }
}
