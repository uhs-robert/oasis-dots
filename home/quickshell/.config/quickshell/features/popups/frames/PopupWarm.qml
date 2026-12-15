import QtQuick
import qs.features.popups

// The early map of one popup window (Popups.warm): while a hover on the popup's module runs its open delay, the window
// maps empty so the map latency passes inside the delay and the open finds it mapped. The host (Popup.qml) does the
// window work on the signals: it latches the placement (latch), shows the window (map) and hides it again (unmap),
// and draws nothing, takes no input and no keyboard while `warmed`.
Item {
    id: root

    required property string popup_name
    property bool passive: false
    // The popup is the open one: an open takes the mapped window over, and then no warm applies.
    property bool wanted: false
    // The host window is mapped (its `visible`).
    property bool window_visible: false
    // Mapped by a warm and not yet taken over by an open.
    property bool warmed: false

    readonly property bool warm_wanted: !root.passive && Popups.warm_name === root.popup_name && Popups.warm_screen_name !== "" && !root.wanted

    signal latch(var anchor, string screen_name, color color)
    signal map()
    signal unmap()

    // An open of the popup took the window over.
    function take_over() {
        root.warmed = false;
    }

    function warm_up() {
        if (root.window_visible) return;
        root.latch(Popups.warm_anchor, Popups.warm_screen_name, Popups.warm_color);
        root.warmed = true;
        root.map();
    }

    function cool_down() {
        if (!root.warmed) return;
        root.warmed = false;
        root.unmap();
    }

    onWarm_wantedChanged: {
        if (root.warm_wanted) root.warm_up();
        else if (!root.wanted) root.cool_down();
    }
    Component.onCompleted: if (root.warm_wanted) root.warm_up()

    // A second warm of this popup from another module or screen: the placement follows, since the window keeps the first.
    Connections {
        target: Popups
        function onWarm_anchorChanged() { root.relatch(); }
        function onWarm_screen_nameChanged() { root.relatch(); }
    }
    function relatch() {
        if (root.warmed && root.warm_wanted) root.latch(Popups.warm_anchor, Popups.warm_screen_name, Popups.warm_color);
    }
}
