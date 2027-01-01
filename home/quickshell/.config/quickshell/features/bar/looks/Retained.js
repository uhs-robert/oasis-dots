.pragma library

// The list behind RetainedKeys.qml: the wanted keys in their order, plus each key that is no longer wanted, held for its
// leave animation until a deadline. An entry is { key, leaving, until }, `until` being 0 unless it is leaving.
// An entry goes at its deadline, not when its delegate reports its animation done: a hidden delegate may never run one.

// Callers hand over whatever the window list gives, which can hold an address not known yet or the same one twice.
function usable_keys(keys) {
    const known = (keys || []).filter(key => key !== undefined && key !== null && key !== "");
    return Array.from(new Set(known.map(String)));
}

// The entries that follow `previous` at `now`, with `next_deadline` (0 when nothing is leaving), the keys `added` and
// `removed`, and `changed`. A wanted key that is still held is revived in its one entry, even past its deadline.
// Wanted keys always keep the caller's order. `order`, a compare function the caller's order already follows, places the
// leaving ones among them; without it each stays after the entry it followed.
function retain(previous, keys, leave_ms, now, order) {
    const wanted = usable_keys(keys);
    const wanted_set = new Set(wanted);
    const previous_keys = new Set(previous.map(entry => entry.key));
    const entries = wanted.map(key => ({ key: key, leaving: false, until: 0 }));
    const removed = [];
    let next_deadline = 0;
    let neighbour = "";
    for (const entry of previous) {
        if (!wanted_set.has(entry.key)) {
            const full_leave = now + (leave_ms > 0 ? leave_ms : 0);
            // The cap also keeps a clock set back from stretching the leave.
            const until = entry.leaving ? Math.min(entry.until, full_leave) : full_leave;
            if (until <= now) {
                removed.push(entry.key);
                continue;
            }
            entries.splice(leaving_place(entries, entry.key, neighbour, order), 0, { key: entry.key, leaving: true, until: until });
            next_deadline = next_deadline ? Math.min(next_deadline, until) : until;
        }
        neighbour = entry.key;
    }
    return {
        entries: entries,
        next_deadline: next_deadline,
        added: wanted.filter(key => !previous_keys.has(key)),
        removed: removed,
        changed: !same_entries(previous, entries),
    };
}

function leaving_place(entries, key, neighbour, order) {
    if (!order) return entries.findIndex(other => other.key === neighbour) + 1;
    const next = entries.findIndex(other => order(other.key, key) > 0);
    return next < 0 ? entries.length : next;
}

// The bar's own workspace order for `order`: numbers ascending, then the special workspaces by name.
function workspace_order(a, b) {
    const a_special = a.startsWith("special:");
    if (a_special !== b.startsWith("special:")) return a_special ? 1 : -1;
    if (!a_special) return Number(a) - Number(b);
    return a < b ? -1 : a > b ? 1 : 0;
}

function same_entries(before, after) {
    return before.length === after.length && before.every((entry, i) =>
        entry.key === after[i].key && entry.leaving === after[i].leaving && entry.until === after[i].until);
}

// True for a key that is not held at all: a delegate being destroyed still asks, and must not start back in.
function is_leaving(entries, key) {
    const entry = entries.find(other => other.key === String(key));
    return !entry || entry.leaving;
}
