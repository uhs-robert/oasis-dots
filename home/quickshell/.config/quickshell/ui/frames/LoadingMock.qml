pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// TEMPORARY: picks which loading animation ScanLine draws, for the Reticle loading mock review. Drop with the winner.
// qs ipc call loadmock set current|lockon|trace|ranging, and `demo on|off` for a test panel of chips.
Singleton {
    id: root

    property string mode: "current"
    property bool demo: false

    IpcHandler {
        target: "loadmock"

        function set(name: string): string {
            root.mode = name;
            return root.mode;
        }

        function demo(state: string): void {
            root.demo = state === "on";
        }
    }

    // Referencing the singleton from shell.qml instantiates it, so the IPC target exists before any ScanLine runs.
    readonly property var touch: 0
}
