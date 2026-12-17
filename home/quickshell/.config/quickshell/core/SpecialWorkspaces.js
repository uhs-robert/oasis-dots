.pragma library

// Which special workspace each monitor shows, and which monitor's bar lists each one. `state` is
// { monitor_name: special_name }; a monitor with none open maps to "" or is absent. It is replaced, never edited, so a
// binding on it updates.

// `activespecialv2` data is `ID,NAME,MONITOR`. Hyprland writes the workspace name as both ID and NAME, so a name with a
// comma shows up as `special:a,b,special:a,b,MON`: the monitor is after the last comma, and the rest splits at the comma
// in the middle when both halves match. A closed special has an empty name (`,,MON`).
function parse_active(data) {
    const text = String(data === undefined || data === null ? "" : data);
    const last = text.lastIndexOf(",");
    if (last < 0) return null;
    const monitor = text.slice(last + 1);
    const rest = text.slice(0, last);
    if (monitor === "") return null;
    let name;
    const middle = (rest.length - 1) / 2;
    if (Number.isInteger(middle) && rest[middle] === "," && rest.slice(0, middle) === rest.slice(middle + 1)) name = rest.slice(middle + 1);
    else {
        const first = rest.indexOf(",");
        if (first < 0) return null;
        name = rest.slice(first + 1);
    }
    return { monitor: monitor, name: name };
}

// An event always wins over the seed: it was sent after the state it carries, so it is at least as new as any read made
// before it arrived.
function follow(state, data) {
    const parsed = parse_active(data);
    if (!parsed || state[parsed.monitor] === parsed.name) return state;
    return Object.assign({}, state, { [parsed.monitor]: parsed.name });
}

// `hyprctl -j monitors` objects. Fills only monitors no event has spoken for, so a seed that arrives late never
// overwrites a newer event.
function seed(state, monitors) {
    let next = state;
    for (const monitor of Array.isArray(monitors) ? monitors : []) {
        if (!monitor || typeof monitor.name !== "string" || monitor.name in next) continue;
        const special = monitor.specialWorkspace;
        if (next === state) next = Object.assign({}, state);
        next[monitor.name] = special && typeof special.name === "string" ? special.name : "";
    }
    return next;
}

// A monitor that went away takes its special workspace with it.
function forget(state, monitor_name) {
    if (!(monitor_name in state)) return state;
    const next = Object.assign({}, state);
    delete next[monitor_name];
    return next;
}

// The special workspace open on a monitor, "" for none.
function open_on(state, monitor_name) {
    return state[monitor_name] || "";
}

// "special:scratchpad" -> "scratchpad", the form `toggle_special` takes.
function short_name(name) {
    return String(name).replace(/^special:/, "");
}

// A Lua string literal: quotes, backslashes and control characters escaped (JSON's \uXXXX is not Lua).
function lua_quote(text) {
    return '"' + String(text).replace(/[\\"\u0000-\u001f]/g, c => c === "\\" || c === '"' ? "\\" + c : "\\" + String(c.charCodeAt(0)).padStart(3, "0")) + '"';
}

// `hyprctl eval` chunk that opens a hidden special workspace on a monitor, or hides the one open there. toggle_special
// acts on the focused monitor, so focus goes to this monitor first, in the same chunk.
function toggle_lua(name, monitor_name) {
    return "hl.dispatch(hl.dsp.focus({ monitor = " + lua_quote(monitor_name) + " })); hl.dispatch(hl.dsp.workspace.toggle_special(" + lua_quote(short_name(name)) + "))";
}

function is_special(name) {
    return String(name || "").startsWith("special:");
}

// Workspaces as hyprctl lists them -> { special_name: monitor_name }.
function homes_of(workspaces) {
    const homes = {};
    for (const ws of Array.isArray(workspaces) ? workspaces : []) {
        if (ws && is_special(ws.name) && ws.monitor) homes[ws.name] = ws.monitor;
    }
    return homes;
}

// The special workspaces a monitor's bar lists, sorted by name: one that is open belongs to the monitor showing it, a
// hidden one to the monitor Hyprland reports for it, which is where it was last open or else where it was created.
// With `show_hidden` false, only the open ones are listed.
function names_on(names, state, homes, monitor_name, show_hidden) {
    return names.filter(name => {
        const shown_on = Object.keys(state).find(m => state[m] === name);
        return (shown_on || (show_hidden ? homes[name] : undefined)) === monitor_name;
    }).sort();
}

// The special workspace open on a monitor when the bar lists it, "" for none. One without windows is not listed, and then
// the normal workspace under it keeps its focused look, so some entry always has it.
function open_among(listed_names, state, monitor_name) {
    const name = open_on(state, monitor_name);
    return listed_names.includes(name) ? name : "";
}

// How the bar draws a workspace: focused, or only active (shown on its monitor). Hyprland keeps the normal workspace
// focused under an open special one, and the bar shows that one as focused instead.
function entry_state(ws, open_name) {
    if (is_special(ws.name)) return { focused: ws.name === open_name, active: ws.name === open_name };
    return { focused: ws.focused && open_name === "", active: ws.active };
}

// The mark a bar entry wears in place of a workspace number: the first letter of the name.
function letter(name) {
    return short_name(name).charAt(0).toUpperCase();
}
