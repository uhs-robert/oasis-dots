import Quickshell
import Quickshell.Io

// No unlock here: only a PAM success ends the lock.
Scope {
    id: root

    // Kept off the IpcHandler, which exposes every property it has.
    property var previewer: null

    IpcHandler {
        target: "lock"

        // Creates the Lock singleton at startup, so locking never waits on it.
        readonly property bool locked: Lock.locked

        // "ok" when a new lock starts, "locked" when one is already up, "handed-off" when a hyprlock replaced it, "failed"
        // otherwise.
        function lock(): string {
            return Lock.lock();
        }

        // Like lock(), but the music stays silent until the first key press.
        function lock_auto(): string {
            return Lock.lock(true);
        }

        // Shows a lock skin in a normal overlay window with fake state; the session lock and PAM are never touched.
        function preview(name: string): string {
            return root.previewer ? root.previewer.open(name) : "unavailable";
        }

        function preview_close(): string {
            if (root.previewer) root.previewer.close();
            return "ok";
        }

        // "secure" once the compositor confirms, "pending" before that, "handed-off" once a hyprlock replaced it, else "unlocked".
        function state(): string {
            return Lock.state();
        }

        // For lock-flag and lock-screen.sh, just before they start hyprlock. Returns the state it leaves.
        function handoff(): string {
            return Lock.hand_off();
        }
    }
}
