.pragma library

// What the compact KeepTabs module draws, pure so a node test covers it.

// Sessions listed in the tooltip, one "STATE<TAB>title" line each, whatever their state.
function total_sessions(tooltip) {
    return tooltip.split("\n").filter(l => /^[A-Z]+\t/.test(l)).length;
}

// keeptabs-status emits its glyph groups in priority order (waiting, done, running), with the idle glyph alone when
// nothing else is active, so the first group is the winner. The count is every session, idle included.
function compact_group(groups, tooltip) {
    if (groups.length === 0) return null;
    return Object.assign({}, groups[0], { count: String(total_sessions(tooltip)) });
}
