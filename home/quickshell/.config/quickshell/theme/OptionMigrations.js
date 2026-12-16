.pragma library

// What a saved Theme option becomes when its row changed shape; Style.load_options runs each on a theme_options.json older than the version that introduced it,
// before the value is checked against the row's choices (an old value is not one yet).

// The Screen frame row used to hold "plain" with the corner profile in a separate Corners row. "plain" becomes the
// corner that style was drawing: its saved Corners choice, else the style's own hint, else round.
function screen_frame_from_plain(saved_corner, hint_corner, corners) {
    if (corners.indexOf(saved_corner) >= 0) return saved_corner;
    if (corners.indexOf(hint_corner) >= 0) return hint_corner;
    return "round";
}

// Version 4 split the Screen frame row: it became On/Off and its corner moved to the Corner style row. A style's saved
// options `saved` (screen_frame already a corner, see above) give { screen_frame: true, corner_style: v } for a saved
// corner and nothing for Off, which is the default. An unknown value is dropped as before, leaving the frame off.
function frame_to_bool(saved, corners) {
    const v = saved.screen_frame;
    if (typeof v === "boolean") return {};
    if (typeof v === "string" && corners.indexOf(v) >= 0) return { screen_frame: true, corner_style: v };
    return {};
}

// Flush single windows moved from each style to one global setting: off if any style had saved it off, so a choice to
// turn it off is never undone, and on otherwise.
function flush_from_styles(data) {
    for (const name in data) {
        if (data[name] && typeof data[name] === "object" && data[name].screen_frame_flush === false) return false;
    }
    return true;
}

// Version 5 made Controller glyphs an On/Off row: it held "all", "labeled", "dpad" or "off". Any mode but "off" is On,
// which is the default, so only "off" is carried over (as false). A boolean passes unchanged.
function glyphs_to_bool(saved) {
    const v = saved.controller_glyphs;
    if (typeof v !== "string") return {};
    return { controller_glyphs: v !== "off" };
}

// Version 6 folded the Peak style into Reticle. The peak options row replaces the old reticle row (that one set the
// look Peak replaced), and a layout or skin value "peak" saved under any other style is now "reticle". Returns a new
// object; a file with no peak row, or a peak row that is not an object, keeps its reticle row.
const borrowed_peak_keys = ["picker_skin", "overview_skin", "osd_layout", "weather_header", "popup_layout", "keeptabs_layout", "bar_icon_set"];
function peak_to_reticle(data) {
    const out = {};
    for (const name in data) {
        const row = data[name];
        if (name === "peak" || row === null || typeof row !== "object" || Array.isArray(row)) {
            out[name] = row;
            continue;
        }
        out[name] = Object.assign({}, row);
        for (const key of borrowed_peak_keys) {
            if (out[name][key] === "peak") out[name][key] = "reticle";
        }
    }
    const peak = out.peak;
    delete out.peak;
    if (peak !== null && typeof peak === "object" && !Array.isArray(peak)) {
        const mine = Object.assign({}, peak);
        for (const key of borrowed_peak_keys) {
            if (mine[key] === "peak") mine[key] = "reticle";
        }
        out.reticle = mine;
    }
    return out;
}

// A saved style name under its current name. `renamed` maps old names to new ones; a name it lacks, or that is not a
// string, comes back unchanged.
function renamed_style(name, renamed) {
    return typeof name === "string" && Object.prototype.hasOwnProperty.call(renamed, name) ? renamed[name] : name;
}

// Version 7 replaced the Popup layout row with Popup grid. A saved choice is carried over as the grid it meant, against `style_layout`, the
// style's own popup_layout: "reticle" on a style that is not Reticle turns the grid on, "" on a style that is turns it off, and anything else
// (the style's own value) changes nothing.
function popup_layout_to_grid(saved, style_layout) {
    if (saved === "reticle" && style_layout !== "reticle") return { grid_layout: "grid" };
    if (saved === "" && style_layout === "reticle") return { grid_layout: "list" };
    return {};
}
