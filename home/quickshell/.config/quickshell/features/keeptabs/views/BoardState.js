.pragma library
.import "KeeptabsFormat.js" as Fmt

// GoldenEye's status board: the four states in the order keeptabs-pick lists them, and the lines of its table.
const order = ["waiting", "done", "running", "idle"];
const words = { waiting: "AWAITING ORDERS", running: "IN PROGRESS", done: "COMPLETED", idle: "STANDBY" };

// The table top to bottom: { head: true, state } above each run of one state, then { head: false, state, index }
// for each session in it, `index` being its place in `sessions`.
function lines(sessions) {
    const out = [];
    let last = "";
    sessions.forEach((s, i) => {
        const state = Fmt.group_of(s.state);
        if (state !== last) out.push({ head: true, state: state });
        out.push({ head: false, state: state, index: i });
        last = state;
    });
    return out;
}

// `near` is a limit Claude already warns about.
function limit_tag(near, percent) {
    if (percent >= 100) return "LIMIT HIT";
    return near ? "NEAR LIMIT" : "";
}
