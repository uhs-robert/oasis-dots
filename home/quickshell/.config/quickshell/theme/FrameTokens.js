.pragma library

// The screen frame's token-dependent choices, kept out of Style.qml so tests/island_shapes.js can run them.

// The frame line's colour on the focused monitor or another: the style's screen_frame_panes pair when it has one, else `bar` (the bar border and its dimmed mix).
function rim_color(panes, focused, bar_focused, bar_other) {
    if (panes) return focused ? panes.active : panes.inactive;
    return focused ? bar_focused : bar_other;
}

// The line's width, drawn by ScreenFrame and sent to Hyprland as its border size by ScreenFrameSync: tmux's pane lines are one cell wide, whatever the bar border is.
function rim_width(panes, bar_border_width) {
    return panes ? 1 : bar_border_width;
}

// Whether the tiled popups (Start, Calendar, Volume, Battery, System, Bluetooth, the power prompt) draw their tiles: "grid" always, "list" never, and "" (the default) where the popup layout is
// Reticle. The value is "grid", not "reticle", so no style's own grid_layout has to name another style.
function grid_on(grid_layout, popup_layout) {
    return grid_layout === "grid" || (grid_layout !== "list" && popup_layout === "reticle");
}

// Whether the tray popup draws its icon grid: "grid" always, "list" never, and "" (the default) wherever the tiled popups are on (`grid`, from grid_on).
function tray_grid_on(tray_layout, grid) {
    return tray_layout === "grid" || (tray_layout !== "list" && grid);
}

// The Corner style row's choices: the one corner a style is fixed to (`only`), else every corner.
function row_choices(only, all) {
    return only ? [only] : all;
}

// The corner a style draws when nothing is chosen: the one it is fixed to, else its screen_frame_corners hint, else round.
function natural_corner(tokens, corners) {
    if (tokens.screen_frame_only) return tokens.screen_frame_only;
    return corners.indexOf(tokens.screen_frame_corners) >= 0 ? tokens.screen_frame_corners : "round";
}

// The corner profile a token set draws, frame on or off: the fixed one, else the chosen corner_style, else the natural corner.
function corner_of(tokens, corners) {
    if (tokens.screen_frame_only) return tokens.screen_frame_only;
    return corners.indexOf(tokens.corner_style) >= 0 ? tokens.corner_style : natural_corner(tokens, corners);
}

// Whether the corner counts as a choice: a picked Corner style (saved, even the natural corner), or the natural corner
// of a style that declares it part of its default look (corner_default_applies).
function corner_chosen(tokens, corners) {
    return corners.indexOf(tokens.corner_style) >= 0 || tokens.corner_default_applies === true;
}

// Whether the Corner style reaches Hyprland and the apps: always with the frame on, with it off only where
// corner_chosen, so the other untouched styles leave the owner's own window rounding as it is.
function corner_applies(frame_on, corner_chosen) {
    return frame_on || corner_chosen;
}

// What ScreenFrameSync tells Hyprland: "frame" when a screen draws the frame, "corner" for the Corner style alone (the
// frame off, or on but drawn on no screen, as with only side bars), else "clear" to leave the owner's own values.
function sync_mode(frame_on, any_frame, corner_sent) {
    if (frame_on && any_frame) return "frame";
    return corner_sent ? "corner" : "clear";
}

// Whether a token set draws the screen frame: a style that offers it, with it switched on.
function frame_on(tokens) {
    return offered(tokens) && tokens.screen_frame === true;
}

// Whether a style offers the screen frame at all. Lualine is offered it: it runs as a strip along the frame's bar edge (Bar).
function offered(tokens) {
    return tokens.screen_frame_offered !== false;
}

// Whether a frame forces the bar to the full-bar shape. Lualine stays as it is: it has no Island shape row and draws its own sections.
function forces_full_bar(tokens) {
    return !tokens.bar_lualine && tokens.bar_island_shape !== "full";
}

// The monitors that draw the frame, as Hyprland monitor strings for ScreenFrame.set's list: "desc:" and the
// description, which survives a replug that renames the connector, else the connector name. The connector also stands
// in for a description two screens share or another screen's starts with (Hyprland's desc: picks the first prefix match) or one holding "]" (it would
// end the m[] selector frame.lua puts it in). Each screen is { name, description, framed }. null when every screen is
// framed: frame.lua then sets the global options as before, which other window rules (the selection border) override.
function framed_monitors(screens) {
    if (screens.length > 0 && screens.every(s => s.framed)) return null;
    const shared = d => screens.filter(s => (s.description || "").startsWith(d)).length > 1;
    const keys = [];
    for (const s of screens) {
        if (!s.framed) continue;
        const usable = s.description && s.description.indexOf("]") < 0 && !shared(s.description);
        const key = usable ? "desc:" + s.description : s.name;
        if (key && keys.indexOf(key) < 0) keys.push(key);
    }
    return keys;
}

// A list of strings as a Lua table literal, for a Hyprland dispatch: JSON's string quoting is valid Lua for text with no control characters. null is nil.
function lua_string_list(items) {
    if (items === null) return "nil";
    return "{" + items.map(s => JSON.stringify(String(s))).join(", ") + "}";
}
