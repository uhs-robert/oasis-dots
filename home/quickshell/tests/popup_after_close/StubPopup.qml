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
    property int maps: 0
    property int unmaps: 0
    property int latches: 0
    readonly property bool warmed: warm_state.warmed

    visible: false

    PopupWarm {
        id: warm_state
        popup_name: root.popup_name
        wanted: root.wanted
        window_visible: root.visible
        onLatch: (anchor, screen_name, color) => {
            root.held_anchor = anchor;
            root.held_screen_name = screen_name;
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
            root.held_anchor = Popups.open_anchor;
            root.held_screen_name = Popups.open_screen_name;
            warm_state.take_over();
            if (!root.visible) {
                root.visible = true;
                root.maps++;
            }
        } else if (root.visible) root.visible = false;
    }
}
