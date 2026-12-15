import QtQuick
import QtQuick.Window
import qs.features.popups

// Stands in for frames/Popup.qml in the popup_after_close harness: the same PopupWarm and the same latch, map and
// unmap handling, in an offscreen Window. It counts what the real window would do, so a scenario can tell a double map from one.
Window {
    id: root

    property string popup_name: ""
    readonly property bool wanted: Popups.open_name === root.popup_name && Popups.open_screen_name !== ""
    property var held_anchor: null
    property string held_screen_name: ""
    property color held_color: "#000000"
    property int maps: 0
    property int unmaps: 0
    property int latches: 0
    // How long the window stays visible after its popup closes, like the real close animation. 0 hides it at once.
    property int fold_ms: 0
    readonly property bool warmed: warm_state.warmed

    visible: false

    PopupWarm {
        id: warm_state
        popup_name: root.popup_name
        wanted: root.wanted
        window_visible: root.visible
        held_screen_name: root.held_screen_name
        onLatch: (anchor, screen_name, color) => {
            root.held_anchor = anchor;
            root.held_screen_name = screen_name;
            root.held_color = color;
            root.latches++;
        }
        onMap: {
            root.visible = true;
            root.maps++;
        }
        onUnmap: {
            root.visible = false;
            root.held_anchor = null;
            root.unmaps++;
        }
    }

    onWantedChanged: {
        if (root.wanted) {
            warm_state.take_over(Popups.open_screen_name);
            root.held_anchor = Popups.open_anchor;
            root.held_screen_name = Popups.open_screen_name;
            if (!root.visible) {
                root.visible = true;
                root.maps++;
            }
        } else if (root.visible) {
            if (root.fold_ms > 0) fold_timer.restart();
            else root.visible = false;
        }
    }

    Timer {
        id: fold_timer
        interval: root.fold_ms
        onTriggered: {
            root.visible = false;
            root.held_anchor = null;
        }
    }
}
