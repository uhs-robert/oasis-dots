pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property var materia_palette: ({ alert: "red" })
    readonly property color frame_color: "navy"
    readonly property color frame_border_color: "white"
    readonly property color frame_inset_color: "gray"
    readonly property string font_family: "Sans"

    function fs(k) {
        return 14 + k;
    }
}
