pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs.core
import qs.theme
// Skins load by URL; importing the folder lets Quickshell register the component folders they import.
import qs.features.lock.skins
import qs.features.lock.skins.ui
import qs.features.popups
import qs.features.audio
import "skins/ui/SkinWatch.js" as SkinRules

// The session lock: one surface per screen, unlocked only by a PAM success, or by release() once a hyprlock that took it
// over exited with success.
Singleton {
    id: root

    // Must stay the first child: reloads match children by index and this restores `locked` before the lock reloads.
    PersistentProperties {
        id: persist
        reloadableId: "lock_state"
        property bool locked: false
        // Set once the compositor confirmed this lock, so a later end is a lost lock, not a refusal.
        property bool held: false
        property bool heal_checked: false
        property bool healing: false
        // Set just before a script's hyprlock replaces this lock (misc:allow_session_lock_restore). Hyprland sends the
        // replaced lock no event, so only the script that starts hyprlock knows.
        property bool handed_off: false
        // JSON map of output name to backdrop screenshot, kept so a reload while locked still draws it.
        property string backdrops: ""

        onLockedChanged: if (!persist.locked) persist.handed_off = false

        onLoaded: {
            if (persist.heal_checked) return;
            persist.heal_checked = true;
            capture.clear();
            heal_check.running = true;
        }
    }

    readonly property bool locked: persist.locked
    property string buffer: ""
    property string pending: ""
    property bool checking: false
    property bool failed: false
    property int fail_count: 0
    property string message: ""
    property string prompt: ""
    property string pam_error: ""
    property bool caps_lock: false
    // True for a while after each key, so the caret only blinks while someone is typing.
    property bool typing: false
    property bool quitting: false
    // PAM succeeded; the session opens once the skin's unlock animation (unlock_ms) has played.
    property bool granted: false
    property int unlock_ms: 0
    property bool saver: false
    property bool music_armed: false
    property bool insert: false
    property bool arm_on_engage: false
    // Set when the skin hit a runtime error during this lock: every screen shows the generic one until the next lock.
    property bool skin_failed: false
    property string skin_failed_name: ""
    readonly property url generic_url: Qt.resolvedUrl("LockScreen.qml")
    // True for the moment engage() sets `locked`: the watcher's start marker must reach the log before the skin loads,
    // or an error the skin throws while loading would come before the marker and never count.
    property bool engaging: false
    readonly property string flag_script: Quickshell.shellDir + "/scripts/lock-flag"
    readonly property var backdrop_files: {
        try {
            return JSON.parse(persist.backdrops || "{}");
        } catch (e) {
            return {};
        }
    }

    signal rejected

    // Screenshots the outputs first when the screen draws a backdrop; the lock follows within capture.cap_ms.
    // A manual lock starts its music right away; an automatic one (`auto`) waits for the first key.
    function lock(auto) {
        if (persist.locked) return "locked";
        root.clear_skin_failure();
        if (capture.running) {
            if (!auto) root.arm_on_engage = true;
            return "ok";
        }
        root.arm_on_engage = !auto;
        Popups.close();
        if (!root.wants_backdrop()) return root.engage({});
        capture.start(Quickshell.screens.map(s => s.name));
        return "ok";
    }

    function engage(files) {
        if (persist.locked) return "locked";
        root.reset_input();
        root.fail_count = 0;
        root.message = "";
        root.granted = false;
        root.disarm_music();
        if (root.arm_on_engage) root.arm_music();
        root.arm_on_engage = false;
        live_ctx.scene = "";
        root.clear_skin_failure();
        root.wake();
        key_grace_timer.stop();
        persist.held = false;
        persist.backdrops = JSON.stringify(files);
        root.engaging = true;
        persist.locked = true;
        root.engaging = false;
        if (!session_lock.locked) {
            persist.locked = false;
            root.drop_backdrop();
            return "failed";
        }
        ThemeAudio.play_lock("lock");
        return "ok";
    }

    // The generic screen draws the backdrop unless it is off; skins in backdrop_skins always take one for their own intro.
    // Resolved URLs rather than a path suffix: they compare equal to LockSkins.url_for wherever the folder lives, and qml_paths checks each file exists.
    readonly property var backdrop_skins: [Qt.resolvedUrl("skins/Goldeneye.qml")]

    function wants_backdrop(style_name) {
        const url = String(root.skin_url(style_name));
        if (root.backdrop_skins.some(skin => String(skin) === url)) return true;
        return Style.lock_backdrop !== "off" && url === String(root.generic_url);
    }

    function drop_backdrop() {
        persist.backdrops = "";
        capture.clear();
    }

    // A fresh qs found the lock of a dead qs: take it over, else hand the screen to hyprlock.
    function heal() {
        console.warn("Lock: taking over the session lock of a qs that exited");
        persist.healing = true;
        Quickshell.execDetached(["notify-send", "-a", "Lock", "-i", "system-lock-screen", "Session re-locked after the bar restarted"]);
        if (root.engage({}) === "failed") root.heal_fallback();
    }

    function heal_fallback() {
        persist.healing = false;
        Quickshell.execDetached([root.flag_script, "hyprlock", String(Quickshell.processId)]);
    }

    function state() {
        if (capture.running) return "pending";
        if (!persist.locked) return "unlocked";
        if (persist.handed_off) return "handed-off";
        return session_lock.secure ? "secure" : "pending";
    }

    // lock-flag and lock-screen.sh call this just before their hyprlock replaces the lock; a bar holding none ignores it.
    function hand_off() {
        if (persist.locked) persist.handed_off = true;
        return root.state();
    }

    // Called once that hyprlock exited with success. The drop itself waits for release_check.
    function release() {
        if (!persist.locked || !persist.handed_off) return "refused";
        release_check.running = true;
        return "checking";
    }

    function reset_input() {
        root.buffer = "";
        root.insert = false;
        root.pending = "";
        root.checking = false;
        root.failed = false;
        root.prompt = "";
        root.pam_error = "";
    }

    function submit() {
        if (root.checking || root.buffer === "") return;
        root.failed = false;
        root.message = "";
        root.pam_error = "";
        if (pam.active && pam.responseRequired) {
            const answer = root.buffer;
            root.buffer = "";
            root.checking = true;
            watchdog.restart();
            pam.respond(answer);
            return;
        }
        root.pending = root.buffer;
        root.buffer = "";
        root.checking = true;
        watchdog.restart();
        if (!pam.start()) root.fail("Could not start authentication");
    }

    function fail(text) {
        watchdog.stop();
        root.checking = false;
        root.pending = "";
        root.prompt = "";
        root.insert = false;
        root.failed = true;
        root.message = text;
        ThemeAudio.play_lock("error");
        root.rejected();
    }

    function arm_music() {
        root.music_armed = true;
        music_timer.restart();
    }

    function disarm_music() {
        root.music_armed = false;
        music_timer.stop();
    }

    function wake() {
        root.saver = false;
        saver_timer.restart();
    }

    // Reboots, powers off or reboots to firmware setup from the lock; the skin asking has already confirmed.
    function power(action) {
        if (!persist.locked || ["reboot", "poweroff", "firmware"].indexOf(action) < 0) return;
        if (action === "firmware") Quickshell.execDetached(["systemctl", "reboot", "--firmware-setup"]);
        else Quickshell.execDetached(["systemctl", action]);
    }

    function finish_unlock() {
        if (!root.granted) return;
        root.granted = false;
        root.disarm_music();
        key_grace_timer.stop();
        persist.locked = false;
        root.drop_backdrop();
        Quickshell.execDetached([root.flag_script, "clear"]);
        if (root.skin_failed_name !== "") {
            console.info("Lock: telling the owner the " + root.skin_failed_name + " skin failed");
            Quickshell.execDetached(["notify-send", "-a", "Lock", "-i", "system-lock-screen", "Lock skin " + root.skin_failed_name + " failed", "The generic screen was used."]);
            root.skin_failed_name = "";
        }
    }

    // The style's skins/<Name>.qml, else the generic screen; `style_name` defaults to the lock's own, which is the
    // generic screen once its skin failed during this lock.
    function skin_url(style_name) {
        if (!style_name && root.skin_failed) return root.generic_url;
        return LockSkins.url_for(style_name || Style.lock_name);
    }

    readonly property bool skin_is_styled: String(LockSkins.url_for(Style.lock_name)) !== String(root.generic_url)

    // "taken" when `skin` defines handle_key(event) and it returns exactly true, "threw" when it throws, else "no".
    // The caller decides what a throw costs: the lock and the preview each swap only their own screen.
    function skin_key_result(event, skin) {
        if (!skin || typeof skin.handle_key !== "function") return "no";
        try {
            return skin.handle_key(event) === true ? "taken" : "no";
        } catch (e) {
            console.warn("Lock: skin handle_key failed: " + e);
            return "threw";
        }
    }

    // Shows the generic screen on every output for the rest of this lock. Only the loaders change: the buffer, INSERT,
    // the PAM conversation and the unlock timer stay as they are. Skipped once PAM succeeded, so the unlock animation plays.
    function skin_fail(reason) {
        if (!persist.locked || root.granted || root.skin_failed || !root.skin_is_styled) return;
        const name = Style.lock_name;
        console.warn("Lock: skin " + LockSkins.file_for(name) + " failed at runtime (" + reason + "), showing the generic screen");
        root.skin_failed_name = Style.label(name);
        live_ctx.scene = "";
        root.skin_failed = true;
    }

    function clear_skin_failure() {
        root.skin_failed = false;
        root.skin_failed_name = "";
    }

    // A held Enter, F11 or F12 would confirm the power or firmware item it just armed after the repeat delay, so their repeats are dropped.
    function held_confirm_key(event) {
        return event.isAutoRepeat && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_F11, Qt.Key_F12].indexOf(event.key) >= 0;
    }

    // NORMAL mode (not insert) offers keys to `skin` while the buffer is empty and PAM waits on nothing; `i` or any typed key enters INSERT, Esc on an empty buffer leaves it.
    function key(event, skin) {
        root.wake();
        key_grace_timer.restart();
        root.arm_music();
        if (root.granted) {
            // A fresh press skips the unlock animation; a held Enter from the submit does not.
            if (!event.isAutoRepeat) {
                unlock_timer.stop();
                root.finish_unlock();
            }
            event.accepted = true;
            return;
        }
        if (root.held_confirm_key(event)) {
            event.accepted = true;
            return;
        }
        root.typing = true;
        typing_timer.restart();
        const ctrl = (event.modifiers & Qt.ControlModifier) && !(event.modifiers & Qt.AltModifier);
        const was_insert = root.insert;
        if (event.key === Qt.Key_Escape && root.insert && root.buffer === "" && !root.checking) root.insert = false;
        const normal = !root.insert && !root.checking && root.buffer === "" && root.prompt === "";
        const route = normal ? SkinRules.offer_key(event.key, event.text, ctrl) : "host";
        if (route !== "host") {
            const result = root.skin_key_result(event, skin);
            if (result === "threw") root.skin_fail("handle_key threw");
            if (result === "taken" && route === "skin") {
                event.accepted = true;
                return;
            }
        }
        if (was_insert && !root.insert) {
            event.accepted = true;
            return;
        }
        if (normal && !ctrl && event.text === "i") {
            root.insert = true;
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.submit();
        } else if (root.checking) {
            // Input waits until PAM answers.
        } else if (event.key === Qt.Key_Escape || (ctrl && event.key === Qt.Key_U)) {
            root.buffer = "";
        } else if (event.key === Qt.Key_Backspace) {
            root.buffer = ctrl ? "" : root.buffer.slice(0, -1);
        } else if (event.key === Qt.Key_CapsLock) {
            root.caps_lock = !root.caps_lock;
        } else if (!ctrl && event.text !== "" && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
            const t = event.text;
            if (t.toUpperCase() !== t.toLowerCase()) root.caps_lock = (t === t.toUpperCase()) !== !!(event.modifiers & Qt.ShiftModifier);
            root.buffer += t;
            root.insert = true;
            root.failed = false;
        } else {
            return;
        }
        event.accepted = true;
    }

    Timer {
        id: music_timer
        interval: 120000
        onTriggered: root.music_armed = false
    }

    // A key press runs the skin's motion for this long even while the load guard is still. The guard is untouched, so it
    // stills the lock again once the grace lapses. Started by keys only: engage and the saver wake do not grant it.
    Timer {
        id: key_grace_timer
        interval: 60000
    }

    Timer {
        id: typing_timer
        interval: 15000
        onTriggered: root.typing = false
    }

    Timer {
        id: watchdog
        interval: 30000
        onTriggered: {
            pam.abort();
            root.fail("Authentication timed out");
        }
    }

    PamContext {
        id: pam
        config: "login"

        onPamMessage: {
            if (pam.responseRequired) {
                if (root.pending !== "") {
                    const answer = root.pending;
                    root.pending = "";
                    pam.respond(answer);
                } else {
                    watchdog.stop();
                    root.checking = false;
                    root.prompt = pam.message;
                }
            } else if (pam.message !== "") {
                if (pam.messageIsError) root.pam_error = root.pam_error === "" ? pam.message : root.pam_error + "\n" + pam.message;
                else root.message = root.message === "" ? pam.message : root.message + "\n" + pam.message;
            }
        }

        onCompleted: result => {
            if (result === PamResult.Success) {
                watchdog.stop();
                root.reset_input();
                root.fail_count = 0;
                root.message = "";
                root.granted = true;
                ThemeAudio.play_lock("unlock");
                const delay = live_ctx.animate ? Math.max(0, Math.min(4000, root.unlock_ms)) : 0;
                if (delay === 0) root.finish_unlock();
                else unlock_timer.restart();
                return;
            }
            root.fail_count += 1;
            if (result === PamResult.MaxTries) root.fail("Too many attempts");
            else if (root.pam_error !== "") root.fail(root.pam_error);
            else root.fail(result === PamResult.Failed ? "Wrong password" : "Authentication error");
        }

        onError: error => root.fail("Authentication error: " + PamError.toString(error))
    }

    WlSessionLock {
        id: session_lock
        locked: persist.locked

        // Fires when the compositor refuses or ends the lock; drop the target so the next lock() can try again.
        onLockedChanged: {
            if (!session_lock.locked && persist.locked) {
                console.warn("Lock: the session lock ended without authentication");
                pam.abort();
                persist.locked = false;
                root.drop_backdrop();
                if (persist.healing) root.heal_fallback();
                else if (persist.held && !root.quitting) lost_clear.restart();
            }
        }

        onSecureChanged: {
            if (session_lock.secure && persist.locked) {
                persist.held = true;
                persist.healing = false;
                Quickshell.execDetached([root.flag_script, "set", String(Quickshell.processId)]);
            }
        }

        WlSessionLockSurface {
            id: surface
            color: Theme.bg_crust

            // Keys live here, not in the loaded screen, so a broken screen still takes the password.
            Item {
                id: key_host
                anchors.fill: parent
                focus: true
                Keys.onPressed: event => root.key(event, screen_loader.item)
                onActiveFocusChanged: if (!key_host.activeFocus && persist.locked) Qt.callLater(key_host.check_focus)
                // A skin can take focus while this output is inactive; activeFocus then never changes, so check on activation.
                readonly property bool window_active: key_host.Window.active
                onWindow_activeChanged: if (key_host.window_active && persist.locked) Qt.callLater(key_host.check_focus)

                // A skin took the keyboard (G2). A surface that lost it because the compositor focused another output's
                // lock is not a theft: its window is no longer active.
                function check_focus() {
                    if (!persist.locked || key_host.activeFocus || !key_host.Window.active) return;
                    if (key_host.Window.activeFocusItem === key_host) return;
                    key_host.forceActiveFocus();
                    root.skin_fail("focus taken");
                }

                ModeIndicator {
                    z: 1000
                    skin: screen_loader.item
                    ctx: live_ctx
                    font_fallback: Style.mono_font
                }

                Loader {
                    id: screen_loader
                    anchors.fill: parent

                    function load(url) {
                        screen_loader.setSource(url, { ctx: live_ctx });
                        if (screen_loader.status === Loader.Error) screen_loader.setSource(root.generic_url, { ctx: live_ctx });
                        if (screen_loader.item && "screen_name" in screen_loader.item) screen_loader.item.screen_name = Qt.binding(() => surface.screen ? surface.screen.name : "");
                        const ms = screen_loader.item ? screen_loader.item.unlock_ms : undefined;
                        root.unlock_ms = typeof ms === "number" ? ms : 0;
                    }

                    Component.onCompleted: screen_loader.load(root.skin_url())

                    Connections {
                        target: root
                        function onSkin_failedChanged() {
                            if (root.skin_failed) screen_loader.load(root.generic_url);
                        }
                    }
                }

                Text {
                    visible: screen_loader.status === Loader.Error
                    anchors.centerIn: parent
                    text: root.checking ? "Checking" : "Locked. Type your password and press Enter. " + "*".repeat(root.buffer.length) + (root.failed ? "\n" + root.message : "")
                    horizontalAlignment: Text.AlignHCenter
                    color: root.failed ? Theme.error : Theme.fg_core
                    font.family: Theme.font_family
                    font.pixelSize: Theme.popup_font_size
                }
            }
        }
    }

    // The compositor ended a held lock while qs lives on (e.g. a forced unlock); a dying qs never gets here.
    Timer {
        id: lost_clear
        interval: 500
        onTriggered: {
            if (!root.quitting && !persist.locked) Quickshell.execDetached([root.flag_script, "clear"]);
        }
    }

    Connections {
        target: Qt.application
        function onAboutToQuit() { root.quitting = true; }
    }

    // Off while the generic screen shows: it has nothing left to swap to.
    SkinWatch {
        owner: "Lock"
        active: (root.engaging || persist.locked) && root.skin_is_styled && !root.skin_failed && !root.granted
        skin_file: LockSkins.file_for(Style.lock_name)
        onFailed: first_line => root.skin_fail(first_line)
    }

    // Dropping a replaced lock while hyprlock still holds the session unlocks the whole session: Hyprland clears its global
    // locked flag on any unlock_and_destroy. So the drop needs a check run now, never an earlier answer or an event.
    Process {
        id: release_check
        command: ["pgrep", "-x", "hyprlock"]
        onExited: code => {
            // pgrep exits 1 only when it found no match: 0 is a running hyprlock, anything else an error.
            if (code !== 1 || !persist.locked || !persist.handed_off) {
                console.warn("Lock: kept the handed-off lock (pgrep exit " + code + ", locked " + persist.locked + ", handed off " + persist.handed_off + ")");
                return;
            }
            console.info("Lock: hyprlock unlocked the session it took over; dropping the replaced lock");
            pam.abort();
            root.reset_input();
            root.disarm_music();
            key_grace_timer.stop();
            persist.locked = false;
            root.drop_backdrop();
            Quickshell.execDetached([root.flag_script, "clear"]);
        }
    }

    Process {
        id: heal_check
        command: [root.flag_script, "check", String(Quickshell.processId)]
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text.trim() === "relock") root.heal();
            }
        }
    }

    Timer {
        id: unlock_timer
        interval: Math.max(1, Math.min(4000, root.unlock_ms))
        onTriggered: root.finish_unlock()
    }

    Timer {
        id: saver_timer
        interval: 30000
        onTriggered: {
            if (!persist.locked) return;
            if (PowerSource.on_ac && !root.granted && !root.checking && root.buffer === "") root.saver = true;
            else saver_timer.restart();
        }
    }

    LockCapture {
        id: capture
        prefix: "qs-lock"
        onFinished: files => root.engage(files)
    }

    Binding {
        target: ThemeAudio
        property: "lock_active"
        value: persist.locked
    }

    Binding {
        target: ThemeAudio
        property: "lock_armed"
        value: root.music_armed
    }

    // Off AC the ctx is already still, so the guard only samples on AC.
    LoadGuard {
        id: load_guard
        active: persist.locked && PowerSource.on_ac
    }

    AgentCpuCap {
        locked: persist.locked
        threads: load_guard.threads
    }

    LockCtx {
        id: live_ctx
        buffer_length: root.buffer.length
        checking: root.checking
        failed: root.failed
        fail_count: root.fail_count
        message: root.message !== "" ? root.message : root.pam_error
        prompt: root.prompt
        caps_lock: root.caps_lock
        typing: root.typing
        insert: root.insert
        granted: root.granted
        saver: root.saver && PowerSource.on_ac
        animate: PowerSource.on_ac && (!load_guard.still || key_grace_timer.running)
        shown: persist.locked
        backdrops: root.backdrop_files
        power_live: true
        sound: true
        music_armed: root.music_armed
    }

    Connections {
        target: root
        function onRejected() { live_ctx.rejected(); }
    }

    Connections {
        target: live_ctx
        function onPower_request(action) { root.power(action); }
    }
}
