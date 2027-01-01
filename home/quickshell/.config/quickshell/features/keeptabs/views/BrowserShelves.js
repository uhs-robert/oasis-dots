.pragma library

// Where BrowserAgents.qml puts each session: one shelf per state, wrapped onto lines of `columns` cubes. Sessions
// are named by their index in the popup's list throughout, so a place never needs translating back.

// groups[i] is session i's state group, and order lists the groups top to bottom. A group with no sessions gets no
// shelf.
function layout(groups, order, columns) {
    const shelves = [];
    const lines = [];
    const places = [];
    for (const group of order) {
        const members = [];
        for (let i = 0; i < groups.length; i++) if (groups[i] === group) members.push(i);
        if (members.length === 0) continue;
        const first_line = lines.length;
        for (let start = 0; start < members.length; start += columns) {
            const line = members.slice(start, start + columns);
            line.forEach((i, column) => places[i] = { shelf: shelves.length, line: lines.length, column: column });
            lines.push(line);
        }
        shelves.push({ group: group, count: members.length, first_line: first_line, line_count: lines.length - first_line });
    }
    return { shelves: shelves, lines: lines, places: places };
}

// dx steps through the list and dy moves a line, both wrapping; a shorter line takes its last cube.
function nav_target(plan, i, dx, dy) {
    const count = plan.places.length;
    if (!plan.places[i]) return 0;
    if (dx !== 0) return ((i + dx) % count + count) % count;
    const place = plan.places[i];
    const line = plan.lines[((place.line + dy) % plan.lines.length + plan.lines.length) % plan.lines.length];
    return line[Math.min(place.column, line.length - 1)];
}

// Every line is one height, and each shelf above adds one gap.
function line_top(line, shelf, line_height, shelf_gap) {
    return line * line_height + shelf * shelf_gap;
}

function content_height(plan, line_height, shelf_gap) {
    if (plan.lines.length === 0) return 0;
    return line_top(plan.lines.length, plan.shelves.length - 1, line_height, shelf_gap);
}

// The scroll position that has session i's line in view, moving as little as possible from content_y. It is also
// brought back inside the content, which matters after the list shrinks.
function scroll_to(plan, i, content_y, view_height, line_height, shelf_gap) {
    let y = content_y;
    const place = plan.places[i];
    if (place && view_height >= line_height) {
        const top = line_top(place.line, place.shelf, line_height, shelf_gap);
        y = Math.max(Math.min(y, top), top + line_height - view_height);
    }
    return Math.max(0, Math.min(y, content_height(plan, line_height, shelf_gap) - view_height));
}

// How far down its shelf a label sits, so that a wrapped shelf scrolled past its first line keeps its label in view.
function label_offset(shelf_top, line_count, content_y, line_height) {
    return Math.max(0, Math.min(content_y - shelf_top, (line_count - 1) * line_height));
}
