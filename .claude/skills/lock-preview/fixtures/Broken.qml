import QtQuick
import Quickshell
import Quickshell.Io

// A lock skin that fails on purpose, for the fallback tests. Never in a skins folder: fallback-test.sh and skin-walk.sh copy it
// into a shadow's or a staged greeter's own tree. The first word of $XDG_RUNTIME_DIR/broken-skin-mode picks the failure,
// read once at load, else `default_mode`: binding, wrong, timer[:ms] (default 2000), checking, granted, key_throw, key_all,
// focus, focus:<output> (only that output's copy takes focus), blank, screen:<output>, spam:<lines> (logs that many lines while loading, then throws) or none.
Item {
    id: root

    property var ctx: null
    property string screen_name: ""
    readonly property int unlock_ms: 900

    FileView {
        id: mode_file
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/broken-skin-mode"
        blockLoading: true
        printErrors: false
    }
    // What a staged greeter gets: no mode file reaches it.
    readonly property string default_mode: "binding"
    readonly property string mode: (mode_file.text().trim().split(/\s+/)[0]) || root.default_mode
    readonly property var missing: undefined

    function fail(where) {
        console.log("Broken skin: failing on purpose (" + root.mode + ", " + where + ")");
        return root.missing.field;
    }

    readonly property string load_label: root.mode === "binding" ? root.fail("binding") : ""
    readonly property string spam_label: root.mode.indexOf("spam:") === 0 ? root.spam(parseInt(root.mode.slice(5))) : ""

    function spam(lines) {
        for (let i = 0; i < lines; i++) console.warn("Broken skin: noise line " + i);
        return root.fail("spam");
    }
    readonly property string screen_label: root.mode.indexOf("screen:") === 0 && root.screen_name === root.mode.slice(7) ? root.fail("screen " + root.screen_name) : ""
    readonly property string phase: root.ctx ? root.ctx.phase : "idle"
    onPhaseChanged: if (root.mode === "wrong" && root.phase === "wrong") root.fail("wrong");

    Connections {
        target: root.ctx
        function onCheckingChanged() { if (root.mode === "checking" && root.ctx.checking) root.fail("checking"); }
        function onGrantedChanged() { if (root.mode === "granted" && root.ctx.granted) root.fail("granted"); }
    }

    readonly property bool timed: root.mode === "timer" || root.mode.indexOf("timer:") === 0

    Timer {
        readonly property bool focus_here: root.mode === "focus" || (root.mode.indexOf("focus:") === 0 && root.screen_name === root.mode.slice(6))
        running: root.timed || focus_here
        interval: root.mode.indexOf("timer:") === 0 ? parseInt(root.mode.slice(6)) : root.mode === "timer" ? 2000 : 1000
        onTriggered: {
            if (root.timed) root.fail("timer");
            else if (focus_here) thief.forceActiveFocus();
        }
    }

    function handle_key(event) {
        if (root.mode === "key_throw") return root.fail("handle_key");
        return root.mode === "key_all";
    }

    Item {
        id: thief
        focus: false
    }

    Rectangle {
        anchors.fill: parent
        visible: root.mode !== "blank"
        color: "#5a0f2e"

        Text {
            anchors.centerIn: parent
            text: "BROKEN SKIN\n" + root.mode + (root.screen_name !== "" ? " on " + root.screen_name : "") + "\n" + "*".repeat(root.ctx ? root.ctx.buffer_length : 0)
            horizontalAlignment: Text.AlignHCenter
            color: "#ffd400"
            font.pixelSize: Math.max(24, root.height / 14)
        }
    }
}
