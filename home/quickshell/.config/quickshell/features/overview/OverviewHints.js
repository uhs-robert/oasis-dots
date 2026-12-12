.pragma library

// The Reticle footer's contents for the overview's mode: the mode box title, the key groups and the closing keys, as
// ReticleHintBar takes them ({ name, keys: [[cap, label], ...] }). Each branch lists the keys the matching branch of
// Overview.footer_text lists, in the same order of precedence, so the two stay in step by reading them side by side.
// `f` holds the flags Overview already has: help_open, save_mode, naming, typing, share_mode, ws_mode, screen_pick,
// swap_address (a string), carrying, marks (the count), esc_closes_search, ws_name.

const hjkl_ws = ["hjkl", "workspace"];
const monitor = ["Ctrl hjkl", "monitor"];
const monitor_n = ["Ctrl 1-9", "monitor"];
const cycle = ["[ ]", "window"];
const special = ["Tab", "special"];
const view = ["f", "view"];
const help = ["?", "help"];

function done(title, groups, footer) {
    return { title: title, groups: groups, footer: footer };
}

function compute(f) {
    const close_keys = [help, ["Esc/q", "close"]];
    const cancel_keys = [help, ["Esc", "cancel"]];

    if (f.help_open) {
        return done("HELP", [{ name: "page", keys: [["?", "back"], ["Esc", "back"]] }], [["q", f.share_mode ? "cancel share" : f.save_mode ? "close without saving" : "close"]]);
    }
    if (f.save_mode) {
        if (f.naming) return done("SAVE", [{ name: "name", keys: [["Enter", "save"], ["Esc", "back to marking"]] }], []);
        return done("SAVE", [
            { name: "mark", keys: [["Space", "mark"], ["V", "mark all here"], ["Enter", "name and save"]] },
            { name: "move", keys: [["hjkl", "move"], cycle, special, view] }
        ], cancel_keys);
    }
    if (f.typing) {
        return done("SEARCH", [
            { name: "match", keys: [["Enter", f.share_mode ? "share" : f.carrying ? "drop here" : "focus"], ["Tab/Down", "next"], ["S-Tab/Up", "previous"]] }
        ], [help, ["Esc", f.esc_closes_search ? "close" : "clear"]]);
    }
    if (f.ws_mode === "monitor") {
        return done("SEND WS", [
            { name: "send", keys: [["Enter", "send workspace " + f.ws_name + " here"]] },
            { name: "monitor", keys: [["hjkl", "monitor"], monitor, monitor_n] }
        ], [help, ["w/s/Esc", "back"], ["q", "close"]]);
    }
    if (f.ws_mode === "swap") {
        return done("SWAP WS", [
            { name: "swap", keys: [["Enter/W", "swap workspace " + f.ws_name + " here"]] },
            { name: "move", keys: [["hjkl", "workspace"], monitor, ["1-9", "workspace"], monitor_n] }
        ], [help, ["Esc", "cancel"], ["q", "close"]]);
    }
    if (f.screen_pick) {
        const monitors = { name: "monitor", keys: [["hjkl", "monitor"], monitor, monitor_n] };
        if (f.share_mode) {
            return done("SCREEN", [{ name: "share", keys: [["Enter", "share screen"], ["r", "region"]] }, monitors, { name: "view", keys: [view] }], [help, ["s/Esc", "back"], ["q", "cancel"]]);
        }
        return done("SCREEN", [{ name: "screen", keys: [[f.carrying ? "m/Enter" : "Enter", f.carrying ? "drop on screen" : "focus screen"]] }, monitors, { name: "view", keys: [view] }], [help, ["s/Esc", "back"], ["q", "close"]]);
    }
    if (f.share_mode) {
        return done("SHARE", [
            { name: "move", keys: [["hjkl", "move"], monitor, ["1-9", "workspace"], monitor_n] },
            { name: "share", keys: [cycle, ["Enter", "share window"], ["s", "screen"], ["r", "region"]] },
            { name: "view", keys: [special, ["/", "search"], view] }
        ], cancel_keys);
    }
    if (f.swap_address !== "") {
        return done("SWAP WIN", [
            { name: "swap", keys: [["m/Enter", "swap"]] },
            { name: "move", keys: [["[ ]", "other window"], hjkl_ws] }
        ], cancel_keys);
    }
    if (f.carrying) {
        return done("CARRY", [
            { name: "target", keys: [hjkl_ws, monitor, ["1-9", "workspace"], monitor_n] },
            { name: "pick", keys: [cycle, ["s", "screen"], special] },
            { name: "drop", keys: [["m/Enter", "drop"]] }
        ], cancel_keys);
    }
    if (f.marks > 0) {
        return done("MARK", [
            { name: "marks", keys: [["Space", "mark"], ["V", "mark all"], ["m", "move " + f.marks], ["x", "close " + f.marks]] },
            { name: "move", keys: [["hjkl", "move"]] }
        ], [help, ["Esc", "clear marks"]]);
    }
    return done("NORMAL", [
        { name: "move", keys: [["hjkl", "tile"], monitor, ["1-9", "workspace"], monitor_n] },
        { name: "window", keys: [["[ ]", "cycle"], ["Enter", "focus"], ["m", "carry"], ["x", "close"]] },
        { name: "act", keys: [["Space", "mark"], ["s", "screen"], ["w", "ws to monitor"], ["W", "swap ws"]] },
        { name: "view", keys: [["/", "search"], ["f", "filmstrip"], special, help, ["Esc/q", "close"]] }
    ], []);
}
