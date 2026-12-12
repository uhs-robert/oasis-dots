.pragma library

// Pure row logic for the Reticle notification center and the toast digit keys (NotificationsReticle.qml, NotificationState.qml),
// kept here so node can test it.

// The app action a digit key invokes: "1" is the first action. Anything else is null.
function action_for_digit(actions, digit) {
    const n = Number(digit);
    if (!Number.isInteger(n) || n < 1 || n > 9) return null;
    return actions[n - 1] || null;
}

// The rows the Reticle center shows, from the popup's typed rows (day headers, app headers and entries, in order). The
// Apps tab keeps one row per app, with its entries only under the expanded app; the other tabs are the entries alone.
// An app row carries the unread count and whether one of its unread entries is critical, taken from all of its entries.
function visible_rows(rows, grouped, expanded, is_critical, is_unread) {
    const out = [];
    let group = null;
    for (const row of rows) {
        if (row.type === "day") continue;
        if (row.type === "app_header") {
            group = { type: "app", name: row.name, icon: row.icon, count: row.count, unread: 0, critical: false, expanded: row.name === expanded };
            out.push(group);
        } else if (row.type === "entry") {
            if (!grouped || group === null) {
                out.push(row);
                continue;
            }
            if (is_unread(row.entry)) {
                group.unread += 1;
                if (is_critical(row.entry)) group.critical = true;
            }
            if (group.expanded) out.push(row);
        }
    }
    return out;
}

// The entries of one app, in row order, whether or not the app is expanded.
function group_entries(rows, name) {
    const out = [];
    let inside = false;
    for (const row of rows) {
        if (row.type === "app_header") inside = row.name === name;
        else if (row.type === "entry" && inside) out.push(row.entry);
    }
    return out;
}

// The app row at or above `index`, for a cursor on one of its entries.
function owning_app(shown, index) {
    for (let i = Math.min(index, shown.length - 1); i >= 0; i--) if (shown[i].type === "app") return i;
    return -1;
}

// The app of the newest notification, named as the Apps rows name it (history is newest first). Empty with no history.
function latest_app(history) {
    if (history.length === 0) return "";
    return history[0].notification ? history[0].notification.appName : "Unknown";
}

// A j/k step clamped to the rows, so a held key stops at the ends.
function step(count, index, delta) {
    if (count <= 0) return 0;
    return Math.max(0, Math.min(count - 1, index + delta));
}

// How many history entries are unread: those not yet read, or read only by opening the center (their id was unread on
// open). Counting history entries, not the ids, drops a dismissed entry and counts a replacement that reuses an id once.
function unread_count(history, unread_ids) {
    return history.filter(e => !e.read || unread_ids.indexOf(e.id) >= 0).length;
}
