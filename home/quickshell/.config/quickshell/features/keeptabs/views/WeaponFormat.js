.pragma library

// What the HEV views (WeaponAgents.qml, WeaponUsage.qml) work out before drawing: slots, rows, the panel's height
// and the readout texts. Kept here so node can test it (tests/keeptabs_weapon.js).

const slot_states = ["waiting", "done", "running", "idle"];
const max_rows = 5;
const context_critical = 85;

function slot_of(session) {
    const known = session ? slot_states.indexOf(session.state) : 0;
    return known < 0 ? slot_states.length - 1 : known;
}

// Sessions arrive waiting, done, running, idle, so each slot's sessions are contiguous.
function slots(sessions) {
    const out = slot_states.map(name => ({ name: name, items: [] }));
    sessions.forEach((session, index) => out[slot_of(session)].items.push({ session: session, index: index }));
    return out;
}

// h/l jump between non-empty slots, keeping the row; j/k walk every session in menu order, stepping into the next
// slot at an end like HL1's weapon scroll.
function nav_target(sessions, i, dx, dy) {
    const all = slots(sessions);
    const s = all.findIndex(slot => slot.items.some(item => item.index === i));
    if (s < 0) return i;
    if (dx !== 0) {
        const row = all[s].items.findIndex(item => item.index === i);
        for (let step = 1; step < all.length; step++) {
            const items = all[((s + dx * step) % all.length + all.length) % all.length].items;
            if (items.length > 0) return items[Math.min(row, items.length - 1)].index;
        }
        return i;
    }
    const order = all.reduce((list, slot) => list.concat(slot.items.map(item => item.index)), []);
    return order[((order.indexOf(i) + dy) % order.length + order.length) % order.length];
}

// The first row shown of `count`, moved no further than it takes to show row `pos`; pos -1 only clamps.
function window_top(top, pos, count) {
    let next = top;
    if (pos >= 0) next = Math.max(pos - max_rows + 1, Math.min(next, pos));
    return Math.max(0, Math.min(next, count - max_rows));
}

function has_context(session) {
    return !!session && session.context_pct !== null && session.context_pct !== undefined;
}

function is_critical(session) {
    return has_context(session) && session.context_pct >= context_critical;
}

// The Agents tab. `m` holds the fixed pixel sizes of its parts. `height`, `list_height` and `warning_room` come from
// the session list alone, so the panel never resizes under a moving cursor: they reserve a two-line selected row,
// both "MORE" lines when any slot scrolls, and the warning line when any session is critical.
function agents_layout(sessions, selected, top, m) {
    if (sessions.length === 0) return { open: 0, rows: [], above: 0, below: 0, scrolls: false, warning: false, warning_room: false, list_height: m.empty, height: m.slots + m.empty + m.footer + 2 * m.gap };
    const all = slots(sessions);
    const fullest = Math.max(...all.map(slot => slot.items.length));
    const shown = Math.min(max_rows, fullest);
    const scrolls = fullest > max_rows;
    const list_height = shown * m.row + (shown - 1) * m.row_gap + (m.selected_row - m.row) + (scrolls ? 2 * (m.more + m.row_gap) : 0);
    const warning_room = sessions.some(is_critical);
    const open = slot_of(sessions[selected]);
    const items = all[open].items;
    const first = window_top(top, -1, items.length);
    return {
        open: open,
        rows: items.slice(first, first + max_rows),
        above: first,
        below: Math.max(0, items.length - first - max_rows),
        scrolls: scrolls,
        warning: is_critical(sessions[selected]),
        warning_room: warning_room,
        list_height: list_height,
        height: m.slots + list_height + (warning_room ? m.warning + m.gap : 0) + m.hud + m.footer + 3 * m.gap
    };
}

function pad2(n) {
    return n < 10 ? "0" + n : "" + n;
}

// Time in a state as the HUD's large number and its small unit: 18 "MIN", 5 "HR 12".
function duration(secs) {
    const s = Math.max(0, Math.floor(secs));
    if (s < 60) return { value: String(s), unit: "SEC" };
    if (s < 3600) return { value: String(Math.floor(s / 60)), unit: "MIN" };
    if (s < 86400) {
        const min = Math.floor(s % 3600 / 60);
        return { value: String(Math.floor(s / 3600)), unit: min ? "HR " + pad2(min) : "HR" };
    }
    const hours = Math.floor(s % 86400 / 3600);
    return { value: String(Math.floor(s / 86400)), unit: hours ? "DAY " + hours + "H" : "DAY" };
}

const day_names = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];

// "SINCE 1:13PM", with the day when it began before today; `clock` formats a Date as the bar's clock does.
function since_text(since_ms, now_ms, clock) {
    const since = new Date(since_ms);
    const today = since.toDateString() === new Date(now_ms).toDateString();
    return "SINCE " + (today ? "" : day_names[since.getDay()] + " ") + clock(since).toUpperCase();
}

const zone_pattern = /\s*\(([^)]*)\)\s*$/;

// The one time zone every reset text names, or "" when they differ or name none.
function common_zone(rows) {
    const zones = rows.filter(r => r.resets !== "").map(r => (zone_pattern.exec(r.resets) || ["", ""])[1]);
    return zones.length > 0 && zones.every(z => z === zones[0]) ? zones[0] : "";
}

// A reset text for a readout; the zone goes when the status line already names it.
function reset_text(resets, shared_zone) {
    const m = zone_pattern.exec(resets);
    return (shared_zone && m && m[1] === shared_zone ? resets.replace(zone_pattern, "") : resets).toUpperCase();
}

// "Current week (all models)" reads WEEK, "Current week (Opus)" WEEK (OPUS).
function limit_name(label) {
    return label.replace(/^Current\s+/i, "").replace(/\s*\(all models\)/i, "").toUpperCase();
}

// The third line under a readout, from UsageProjection.describe; `hits_today` swaps the weekday for TODAY.
function recharge_note(percent, projection, hits_today) {
    if (percent >= 100) return "DEPLETED";
    if (!projection.shown) return "";
    if (!projection.over) return "~" + projection.end_percent + "% USED AT RECHARGE";
    const when = projection.when.toUpperCase();
    return "DEPLETED BY " + (hits_today ? when.replace(/^\S+/, "TODAY") : when);
}
