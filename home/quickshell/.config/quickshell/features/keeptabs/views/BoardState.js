.pragma library
.import "KeeptabsFormat.js" as Fmt
.import "../../../styles/goldeneye/BoardLines.js" as Lines

// GoldenEye's status board: the four states in the order keeptabs-pick lists them, and the lines of its table.
const order = ["waiting", "done", "running", "idle"];
const words = { waiting: "AWAITING ORDERS", running: "IN PROGRESS", done: "COMPLETED", idle: "STANDBY" };

// The table's lines, `index` in them being a session's place in `sessions`.
function lines(sessions) {
    return Lines.lines(sessions, s => Fmt.group_of(s.state));
}

// `near` is a limit Claude already warns about.
function limit_tag(near, percent) {
    if (percent >= 100) return "LIMIT HIT";
    return near ? "NEAR LIMIT" : "";
}
