pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.theme

// A lock skin in a plain overlay window with fake auth state; never touches the session lock or PAM.
Scope {
    id: root

    property bool shown: false
    property string skin: ""
    property string held_screen_name: ""
    // A tint to show instead of Style.lock_tint, or "".
    property string tint: ""

    // `name` is a style, or "" for the lock's own; returns "ok" or "unknown".
    function open(name, tint) {
        const style_name = name === "" || name === "follow" ? Style.lock_name : name;
        if (style_name !== "simple" && !(style_name in Style.styles) && Style.lock_only_names.indexOf(style_name) < 0) return "unknown";
        root.skin = style_name;
        root.tint = tint || "";
        root.reset();
        // Already shown: a new screenshot would catch the preview itself, so keep the one taken.
        if (root.shown) {
            root.load();
            return "ok";
        }
        if (capture.running) return "ok";
        const mon = Hyprland.focusedMonitor;
        root.held_screen_name = mon ? mon.name : "";
        fake.backdrops = {};
        if (!Lock.wants_backdrop(style_name)) {
            root.show();
            return "ok";
        }
        capture.start(root.held_screen_name !== "" ? [root.held_screen_name] : Quickshell.screens.map(s => s.name));
        return "ok";
    }

    function show() {
        root.shown = true;
        root.load();
    }

    function close() {
        replay.stop();
        root.shown = false;
        root.tint = "";
        loader.source = "";
        fake.backdrops = {};
        capture.clear();
    }

    function reset() {
        fake.forced_phase = "";
        fake.buffer_length = 0;
        fake.insert = false;
        fake.checking = false;
        fake.failed = false;
        fake.fail_count = 0;
        fake.message = "";
        fake.granted = false;
        fake.saver = false;
        fake.scene = "";
    }

    function load() {
        if (root.skin === "simple") {
            loader.setSource(Qt.resolvedUrl("LockScreen.qml"), { ctx: fake });
        } else {
            const file = root.skin.charAt(0).toUpperCase() + root.skin.slice(1) + ".qml";
            loader.setSource(Qt.resolvedUrl("skins/" + file), { ctx: fake });
            if (loader.status === Loader.Error) loader.setSource(Qt.resolvedUrl("LockScreen.qml"), { ctx: fake });
        }
        if (loader.item && "screen_name" in loader.item) loader.item.screen_name = root.held_screen_name;
    }

    // Each phase starts from a fresh skin, so an unlock's collapsed tube never carries over.
    function phase(p) {
        replay.stop();
        root.reset();
        if (p === "typing") fake.buffer_length = 3;
        else if (p === "saver") fake.saver = true;
        else if (p === "wrong" || p === "unlock") fake.forced_phase = p;
        root.load();
        fake.forced_phase = "";
        if (p === "wrong") root.fake_fail();
        else if (p === "unlock") root.fake_unlock();
    }

    function fake_fail() {
        fake.buffer_length = 0;
        fake.insert = false;
        fake.fail_count += 1;
        fake.message = "Wrong password";
        fake.failed = true;
        fake.rejected();
    }

    function fake_unlock() {
        fake.buffer_length = 0;
        fake.insert = false;
        fake.granted = true;
        const ms = loader.item && typeof loader.item.unlock_ms === "number" ? loader.item.unlock_ms : 0;
        replay.interval = ms + 900;
        replay.restart();
    }

    LockCtx {
        id: fake
        typing: true
        shown: root.shown
        sound: true
        preview: true
        tint: root.tint !== "" ? root.tint : Style.lock_tint
    }

    LockCapture {
        id: capture
        prefix: "qs-lockpreview"
        onFinished: files => {
            fake.backdrops = files;
            root.show();
        }
    }

    Timer {
        id: replay
        onTriggered: {
            root.reset();
            root.load();
        }
    }

    PanelWindow {
        visible: root.shown
        screen: Quickshell.screens.find(s => s.name === root.held_screen_name) || null
        color: Theme.bg_shadow
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-lock-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Item {
            anchors.fill: parent
            focus: true

            // Esc or q closes; 1-5 pick idle, typing, wrong, unlock, saver; a held Enter, F11 or F12 does nothing, as on the lock; the skin's handle_key goes next; other keys type, Enter fails, Shift+Enter unlocks.
            Keys.onPressed: event => {
                const phases = { "1": "idle", "2": "typing", "3": "wrong", "4": "unlock", "5": "saver" };
                if (event.key === Qt.Key_Escape || event.text === "q") root.close();
                else if (event.text in phases) root.phase(phases[event.text]);
                else if (Lock.held_confirm_key(event)) {
                } else if (!fake.granted && !fake.insert && fake.buffer_length === 0 && Lock.skin_takes(event, loader.item)) {
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (event.modifiers & Qt.ShiftModifier) root.fake_unlock();
                    else root.fake_fail();
                } else if (event.key === Qt.Key_Backspace) fake.buffer_length = Math.max(0, fake.buffer_length - 1);
                else if (!fake.insert && fake.buffer_length === 0 && event.text === "i") fake.insert = true;
                else if (event.text !== "") {
                    fake.insert = true;
                    fake.saver = false;
                    fake.failed = false;
                    fake.buffer_length += 1;
                } else return;
                event.accepted = true;
            }

            Loader {
                id: loader
                anchors.fill: parent
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: root.close()
            }
        }
    }
}
