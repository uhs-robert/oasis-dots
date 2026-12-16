import Quickshell.Io
import "Kinds.js" as Kinds

IpcHandler {
    target: "transition"

    // Plays a kind or a style's transition on every bar, on battery too.
    function play(name: string): void {
        Transitions.request(name, true);
    }

    // TEMPORARY, startup mocks: picks the kind Reticle plays (trace is the current one: trace|lockon|vector|ranging)
    // and replays it at once, covering the bar first so a shot catches the whole intro.
    function use(kind: string): void {
        Kinds.use_reticle(kind);
        Transitions.request(kind, true);
    }
}
