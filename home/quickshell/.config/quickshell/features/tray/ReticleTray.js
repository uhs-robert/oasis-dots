.pragma library

// The maths behind Reticle's tray grid and its inline menu list. Pure, so the node test can run it. The grid is a fixed
// number of columns of icon cells; a menu row is { separator, enabled } (more fields ride along untouched).

const columns = 3;

// The columns that fit `full_width` with `spacing` between them: three, or two when a third-width cell would fall under
// `min_cell`. A zero width (not laid out yet) keeps three, so the grid does not flicker through two on its first frame.
function columns_for(full_width, spacing, min_cell) {
    if (!(full_width > 0)) return columns;
    return (full_width - (columns - 1) * spacing) / columns >= min_cell ? columns : columns - 1;
}

// One cell's width: the column's share of `full_width` with `spacing` between the `count` columns.
function cell_width(full_width, spacing, count) {
    return Math.max(0, (full_width - (count - 1) * spacing) / count);
}

// Whether a menu row can be moved to and triggered.
function selectable(row) {
    return !row.separator && row.enabled;
}

// The next selectable row from `from` by `delta` (1 or -1), wrapping round the list; `from` itself when no other row
// can be picked. -1 as `from` starts from just before the first row going down and just after the last going up.
function step_row(rows, from, delta) {
    const count = rows.length;
    const base = from < 0 && delta < 0 ? count : from;
    for (let i = 1; i <= count; i++) {
        const at = ((base + delta * i) % count + count) % count;
        if (selectable(rows[at])) return at;
    }
    return from;
}

function first_row(rows) {
    return rows.findIndex(selectable);
}

// The row a digit key picks: the nth selectable row, counted from 1; -1 past the end or for a digit over 9.
function pick_row(rows, digit) {
    if (digit < 1 || digit > 9) return -1;
    let seen = 0;
    for (let i = 0; i < rows.length; i++) {
        if (!selectable(rows[i])) continue;
        seen++;
        if (seen === digit) return i;
    }
    return -1;
}

// The number a selectable row shows in its key box, 1 to 9; 0 for a row with none (separator, disabled, or past 9).
function row_number(rows, index) {
    if (!selectable(rows[index])) return 0;
    let seen = 0;
    for (let i = 0; i <= index; i++) if (selectable(rows[i])) seen++;
    return seen <= 9 ? seen : 0;
}

// The entry a delayed pick runs, looked up again when it runs; null drops the pick, as does a disabled entry. Quickshell
// exposes no dbusmenu id, but it keeps one entry object per id across layout refreshes, so the same object is the
// same id. Failing that, the entry now at the same index with the same text, if no other entry has that text: an app
// that gives its entries new ids on each refresh rebuilds every object, and this still finds the pick. A repeated
// label could be a different command shifted into place, so that pick drops.
function resolve_entry(entries, entry, index, text) {
    let found = null;
    if (entry && entries.indexOf(entry) >= 0) found = entry;
    else if (entries[index] && entries[index].text === text && entries.filter(e => e.text === text).length === 1) found = entries[index];
    return found && found.enabled ? found : null;
}

function norm(str) {
    return (str || "").toLowerCase().replace(/[^a-z0-9]/g, "");
}

// The index of the window class that belongs to a tray item, or -1. `classes` is one window class per window. Tray ids
// carry a suffix the class lacks (Betterbird_systray_icon), so it is cut before comparing; a short id only matches a
// class exactly, so "a" does not claim every window. A class contained in the id needs 3 characters too, so a terminal
// class "St" does not claim "steam".
function find_window(classes, item_id, item_title) {
    const id = norm(item_id).replace(/systrayicon$|trayicon$|tray$/, "");
    const title = norm(item_title);
    for (let i = 0; i < classes.length; i++) {
        const cls = norm(classes[i]);
        if (!cls) continue;
        if (cls === id || cls === title || (id.length >= 3 && (cls.includes(id) || (cls.length >= 3 && id.includes(cls))))) return i;
    }
    return -1;
}
