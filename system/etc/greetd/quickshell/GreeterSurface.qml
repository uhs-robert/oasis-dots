// /etc/greetd/quickshell/GreeterSurface.qml
import QtQuick
import qs.theme
import qs.features.lock.skins.ui
// Unused here; Quickshell registers only imported folders, and the skins loaded by URL need these.
import qs.features.lock.skins as Skins
import qs.features.lock.skins.sound as Sound

// One screen of the greeter: the lock skin for the saved lock style, else the simple screen, with the session and power keys under it.
Item {
    id: root

    // Keys live here, not in the skin, so a broken skin still takes the password.
    focus: true
    Keys.onPressed: event => Greeter.key(event, skin_loader.item)
    onActiveFocusChanged: {
        if (root.activeFocus && root.visible) Greeter.mark_ready();
        else if (!root.activeFocus && Greeter.ready) Qt.callLater(root.check_focus);
    }
    onVisibleChanged: if (root.activeFocus && root.visible) Greeter.mark_ready()

    // A skin took the keyboard (as on the lock, Lock.qml): take it back and drop the skin. A screen whose window is no
    // longer active lost it to the compositor, not to the skin.
    function check_focus() {
        if (root.activeFocus || !root.Window.active || root.Window.activeFocusItem === root) return;
        root.forceActiveFocus();
        Greeter.skin_fail("focus taken");
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg_shadow
    }

    ModeIndicator {
        z: 1000
        skin: skin_loader.item
        ctx: Greeter.ctx
        font_fallback: "Share Tech Mono"
    }

    Loader {
        id: skin_loader
        anchors.fill: parent

        function load(file) {
            if (file !== "") skin_loader.setSource(Qt.resolvedUrl("features/lock/skins/" + file), { ctx: Greeter.ctx });
            if (file === "" || skin_loader.status === Loader.Error) skin_loader.setSource(Qt.resolvedUrl("GreeterSimple.qml"), { ctx: Greeter.ctx });
            const ms = skin_loader.item ? skin_loader.item.unlock_ms : undefined;
            Greeter.unlock_ms = typeof ms === "number" ? ms : 0;
        }

        Component.onCompleted: skin_loader.load(Greeter.skin_failed ? "" : Greeter.skin_file)

        Connections {
            target: Greeter
            function onSkin_failedChanged() {
                if (Greeter.skin_failed) skin_loader.load("");
            }
        }
    }

    Text {
        visible: skin_loader.status === Loader.Error
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        text: Greeter.checking ? "Checking" : "Log in as " + Greeter.user + ": type your password and press Enter. " + "*".repeat(Greeter.buffer.length) + (Greeter.failed ? "\n" + Greeter.message : "")
        color: Greeter.failed ? Theme.error : Theme.fg_core
        font.pixelSize: 20
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(2, parent.height * 0.004)
        text: (Greeter.preview ? "PREVIEW · " : "") + "F2 " + Greeter.session.name + "   F10 or SUPER+T text login   F11 reboot   F12 power off"
        color: Theme.fg_dim
        font.family: "Share Tech Mono"
        font.pixelSize: Math.max(11, parent.height * 0.014)
    }
}
