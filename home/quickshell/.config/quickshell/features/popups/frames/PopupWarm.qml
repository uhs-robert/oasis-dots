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
    // The screen the host window is latched to. A mapped layer cannot move to another monitor, so a change of target
    // screen unmaps the window and maps it again (as Popups.open_on does).
    property string held_screen_name: ""

    readonly property bool warm_wanted: !root.passive && Popups.warm_name === root.popup_name && Popups.warm_screen_name !== "" && !root.wanted

    signal latch(var anchor, string screen_name, color color)
    signal map()
    signal unmap()

    // An open of the popup on `screen_name` took the window over. Call it before the host latches the open's placement.
    function take_over(screen_name) {
        if (root.warmed && root.window_visible && root.held_screen_name !== screen_name) root.unmap();
        root.warmed = false;
    }

    function warm_up() {
        if (root.window_visible) return;
        root.latch(Popups.warm_anchor, Popups.warm_screen_name, Popups.warm_color);
        root.warmed = true;
        root.map();
    }

    // A warm asked while the window still folds shut (a hover that came back inside the close animation) found it visible
    // and did nothing. It maps once the close hides the window, if the warm still stands.
    onWindow_visibleChanged: if (!root.window_visible && root.warm_wanted && !root.warmed) root.warm_up()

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
    // Popups says so once all its fields are set, so the color and the anchor never arrive in two steps.
    Connections {
        target: Popups
        function onWarm_retargeted() { root.relatch(); }
    }
    function relatch() {
        if (!root.warmed || !root.warm_wanted) return;
        const remap = root.held_screen_name !== Popups.warm_screen_name;
        if (remap) root.unmap();
        root.latch(Popups.warm_anchor, Popups.warm_screen_name, Popups.warm_color);
        if (remap) root.map();
    }
}
