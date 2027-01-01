.pragma library
.import "../../styles/goldeneye/BoardLines.js" as Lines

// GoldenEye's network board: the order of its list, its tally, its groups and the words for a picked line.

var words = { linked: "LINKED", saved: "SAVED", range: "IN RANGE", hand: "BY HAND" };

function state_of(row) {
    return row.advanced ? "hand" : row.connected ? "linked" : row.known ? "saved" : "range";
}

// Linked, saved, then in range, each strongest first.
function order(networks) {
    const ranks = ["linked", "saved", "range"];
    return networks.slice().sort((a, b) => ranks.indexOf(state_of(a)) - ranks.indexOf(state_of(b)) || b.signalStrength - a.signalStrength);
}

function counts(networks) {
    const states = networks.map(state_of);
    return { saved: states.filter(s => s === "saved").length, range: states.filter(s => s === "range").length };
}

// The board's lines over the popup's rows, the "Advanced…" row included.
function lines(rows) {
    return Lines.lines(rows, state_of);
}

// What the cursor should stay on through a refresh: a network's name, or true for "Advanced…". Null when "Advanced…"
// is the only row, so the cursor goes to the first network that turns up.
function cursor_key(rows, index) {
    const row = rows[index];
    if (!row) return null;
    if (row.advanced) return rows.length > 1 ? true : null;
    return row.name;
}

// The cursor's index in the refreshed rows. -1 is the Wi-Fi switch.
function follow(rows, index, key) {
    if (index < 0) return index;
    const at = rows.findIndex(r => (r.advanced ? true : r.name) === key);
    return at >= 0 ? at : Math.min(index, rows.length - 1);
}

// Why the list holds no network.
function empty_reason(no_wifi_reason, wifi_enabled) {
    if (no_wifi_reason !== "") return "NO RADIO · NO SIGNALS";
    return wifi_enabled ? "NO SIGNALS IN RANGE" : "UPLINK OFF · NO SIGNALS";
}

// What Enter does to a row; `open` is a network that needs no password.
function enter_word(row, open) {
    if (row.advanced) return "ENTER OPENS NMTUI";
    if (row.connected) return "ENTER DISCONNECTS";
    return row.known || open ? "ENTER LINKS" : "ENTER ASKS ACCESS CODE";
}

// nmcli's link speed as the header shows it, "" when it has none.
function speed_text(raw) {
    const speed = raw.trim();
    return speed === "" || speed === "unknown" ? "" : speed.toUpperCase();
}

function percent(strength) {
    return Math.round(strength * 100);
}
