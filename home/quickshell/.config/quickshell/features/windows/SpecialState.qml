pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../../core/SpecialWorkspaces.js" as Special

// The special workspace each monitor shows, and the monitor a hidden one belongs to. The first is read once at start with
// hyprctl, then kept by `activespecialv2`, whose data holds the monitor and name. The handler reads no Hyprland state, so
// an event during logout reads nothing (#1486). Quickshell's own objects stay unread: its monitors lag the event, and
// every special workspace has the id -1 and no monitor there.
Singleton {
    id: root

    property var by_monitor: ({})
    // { special_name: monitor_name }, as hyprctl last reported it.
    readonly property var homes: Special.homes_of(WindowState.hypr_workspaces)

    // The special workspaces among `names` that a monitor's bar lists.
    function names_on(names, monitor_name, show_hidden) {
        return Special.names_on(names, root.by_monitor, root.homes, monitor_name, show_hidden);
    }

    function open_among(listed_names, monitor_name) {
        return Special.open_among(listed_names, root.by_monitor, monitor_name);
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "activespecialv2") root.by_monitor = Special.follow(root.by_monitor, event.data);
            else if (event.name === "monitorremoved") root.by_monitor = Special.forget(root.by_monitor, event.data);
        }
    }

    // Without the seed, a special workspace already open at start is taken for a hidden one until its next event.
    property int seed_retries_left: 5

    Timer {
        id: seed_retry
        interval: 1000
        onTriggered: seed_proc.running = true
    }

    Process {
        id: seed_proc
        running: true
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.by_monitor = Special.seed(root.by_monitor, JSON.parse(text));
                } catch (e) {
                    if (root.seed_retries_left > 0) {
                        root.seed_retries_left -= 1;
                        seed_retry.start();
                    } else {
                        console.warn("SpecialState: monitors read failed:", e);
                    }
                }
            }
        }
    }
}
