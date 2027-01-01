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
function retain(previous, keys, leave_ms, now) {
    const wanted = usable_keys(keys);
    const wanted_set = new Set(wanted);
    const previous_keys = new Set(previous.map(entry => entry.key));
    const entries = wanted.map(key => ({ key: key, leaving: false, until: 0 }));
    const removed = [];
    let next_deadline = 0;
    // A leaving entry goes right after the entry it followed before.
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
            const place = entries.findIndex(other => other.key === neighbour) + 1;
            entries.splice(place, 0, { key: entry.key, leaving: true, until: until });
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

function same_entries(before, after) {
    return before.length === after.length && before.every((entry, i) =>
        entry.key === after[i].key && entry.leaving === after[i].leaving && entry.until === after[i].until);
}

// True for a key that is not held at all: a delegate being destroyed still asks, and must not start back in.
function is_leaving(entries, key) {
    const entry = entries.find(other => other.key === String(key));
    return !entry || entry.leaving;
}
