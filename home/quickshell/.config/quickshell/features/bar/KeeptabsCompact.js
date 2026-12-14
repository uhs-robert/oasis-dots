.pragma library

// What the compact KeepTabs module draws, pure so a node test covers it.

// Sessions listed in the tooltip, one "STATE<TAB>title" line each, whatever their state.
function total_sessions(tooltip) {
    return tooltip.split("\n").filter(l => /^[A-Z]+\t/.test(l)).length;
}

// keeptabs-status emits its glyph groups in priority order (waiting, done, running), with the idle glyph alone when
// nothing else is active, so the first group is the winner. The count is every session, idle included; the group sums
// stand in when the tooltip lists none (an idle group has no number, so it counts as one).
function compact_group(groups, tooltip) {
    if (groups.length === 0) return null;
    let total = total_sessions(tooltip);
    if (total === 0) total = groups.reduce((n, g) => n + (parseInt(g.count) || 1), 0);
    return Object.assign({}, groups[0], { count: String(total) });
}
