import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme

// TEMPORARY: a panel of chips and rows that run a ScanLine, for screenshots of the loading mocks.
PanelWindow {
    id: root

    visible: LoadingMock.demo
    anchors.top: true
    anchors.left: true
    margins.top: 80
    margins.left: 40
    implicitWidth: 420
    implicitHeight: 220
    color: Theme.bg_mantle
    WlrLayershell.namespace: "loadmock-demo"
    exclusionMode: ExclusionMode.Ignore

    component Box: Rectangle {
        color: "transparent"
        border.width: 1
        border.color: Style.bar_border_color
        ScanLine {
            anchors.fill: parent
            active: true
            edge: parent.edge
        }
        property string edge: "bottom"
    }

    Box { x: 20; y: 20; width: 96; height: 28 }
    Box { x: 140; y: 20; width: 170; height: 28 }
    Box { x: 330; y: 20; width: 28; height: 28 }
    Box { x: 20; y: 80; width: 380; height: 44; edge: "left" }
    Box { x: 20; y: 150; width: 380; height: 44 }
}
