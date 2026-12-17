.pragma library

// Which windows asked for attention (a terminal bell, Hyprland's `urgent` event) and have not been looked at yet.
// The state is replaced, never edited, so a binding on it updates:
//   { marked: { address: true }, focused_address, focused_workspace, focused_monitor }
// `follow` reads only the event it is given, so a handler that calls it reads no Hyprland state (#1486). What needs the
// window list (which workspace a window is on, and so whether the owner is looking at it) is `settle` and `marked_keys`,
// which the caller runs from bindings, with the list as an argument.

function initial() {
    return { marked: {}, focused_address: "", focused_workspace: "", focused_monitor: "" };
}

// Hyprland sends addresses without `0x`; Quickshell's toplevels do the same, but a build that adds it must still match.
function normalize(address) {
    return String(address === undefined || address === null ? "" : address).trim().toLowerCase().replace(/^0x/, "");
}

// The key an entry of the bar and a window's workspace share: the name of a special workspace, else the id.
function workspace_key(ws) {
    if (!ws) return "";
    if (String(ws.name || "").startsWith("special:")) return ws.name;
    return ws.id > 0 ? String(ws.id) : "";
}

function without(marked, address) {
    if (!(address in marked)) return marked;
    const next = Object.assign({}, marked);
    delete next[address];
    return next;
}

// The same state with no marks, for the setting turned off; what the focus events taught stays.
function cleared(state) {
    return Object.keys(state.marked).length === 0 ? state : with_state(state, { marked: {} });
}

function with_state(state, changes) {
    return Object.assign({}, state, changes);
}

// A workspace id as workspacev2 and focusedmonv2 carry it; special workspaces (negative ids) are not a focused workspace.
function normal_id(text) {
    const id = Number(text);
    return Number.isInteger(id) && id > 0 ? String(id) : "";
}

// One socket2 event. A window that is focused right now makes no mark, whether its bell came before or after its
// activewindowv2: before, the focus clears it; after, `focused_address` already names it.
function follow(state, name, data) {
    const text = String(data === undefined || data === null ? "" : data);
    switch (name) {
    case "bell":
    case "urgent": {
        const address = normalize(text);
        if (address === "" || address === state.focused_address || address in state.marked) return state;
        return with_state(state, { marked: Object.assign({}, state.marked, { [address]: true }) });
    }
    case "activewindowv2": {
        const address = normalize(text);
        return with_state(state, { focused_address: address, marked: without(state.marked, address) });
    }
    case "closewindow": {
        const address = normalize(text);
        return address in state.marked ? with_state(state, { marked: without(state.marked, address) }) : state;
    }
    case "workspacev2": {
        // ID,NAME of the focused monitor's new workspace.
        const id = normal_id(text.split(",")[0]);
        return id === "" || id === state.focused_workspace ? state : with_state(state, { focused_workspace: id });
    }
    case "focusedmonv2": {
        // MONNAME,WORKSPACEID: the focus moved to another monitor, whose workspace is now the focused one.
        const at = text.lastIndexOf(",");
        if (at < 0) return state;
        const monitor = text.slice(0, at), id = normal_id(text.slice(at + 1));
        return with_state(state, { focused_monitor: monitor, focused_workspace: id === "" ? state.focused_workspace : id });
    }
    default:
        return state;
    }
}

// The workspaces the owner is looking at: the focused monitor's workspace, or, while a special workspace is open there,
// only that special one. The normal workspace under it is shown as not focused, so a bell from its windows stays marked
// until the special closes. Only the focused monitor counts, since a workspace on the other monitor is out of sight
// until the focus goes there. The fallback is what Quickshell's model says, for the time before the first event.
function focus_keys(state, open_special, model_workspace) {
    if (open_special) return [open_special];
    const workspace = state.focused_workspace !== "" ? state.focused_workspace : model_workspace || "";
    return workspace !== "" ? [workspace] : [];
}

// The marks that are already looked at: a mark of the focused window, or of any window on a focused workspace.
function seen(state, workspace_of, keys, active_address) {
    const active = normalize(active_address);
    return Object.keys(state.marked).filter(address => address === active || keys.includes(workspace_of[address]));
}

// The state without its seen marks, the same object when there are none.
function settle(state, workspace_of, keys, active_address) {
    const drop = seen(state, workspace_of, keys, active_address);
    if (drop.length === 0) return state;
    const marked = Object.assign({}, state.marked);
    for (const address of drop) delete marked[address];
    return with_state(state, { marked: marked });
}

// { workspace_key: true } for every workspace that holds a marked window. Resolved at draw time, so a window that moved
// takes its mark with it.
function marked_keys(state, workspace_of) {
    const keys = {};
    for (const address of Object.keys(state.marked)) {
        const key = workspace_of[address];
        if (key) keys[key] = true;
    }
    return keys;
}

// { address: workspace_key } from toplevel-like objects ({ address, workspace: { id, name } }).
function workspace_map(toplevels) {
    const map = {};
    for (const t of Array.isArray(toplevels) ? toplevels : []) {
        if (!t) continue;
        const key = workspace_key(t.workspace);
        if (key) map[normalize(t.address)] = key;
    }
    return map;
}
