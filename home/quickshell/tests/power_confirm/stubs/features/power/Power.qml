pragma Singleton
import QtQuick
import Quickshell

// No run(): the harness can never start a power action.
Singleton {
    readonly property var glyphs: ({})
    readonly property var labels: ({})

    function color(action, st) {
        return "white";
    }
}
