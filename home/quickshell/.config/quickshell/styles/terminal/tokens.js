.pragma library

function overrides(t, ctx) {
    return {
        blurb: "A plain terminal UI: monospace text, boxed panels and bracketed keys.",
        toggle_form: "brackets",
        transport_shape: "bracket",
        grid_layout: "grid",
        grid_footer_size: 15,
        grid_widths: ({ start: 521 }),
        grid_label_place: "border",
        grid_caps: true,
        grid_caps_scope: "labels",
        grid_clock_art: "terminal/GridBlockClock.qml",
        grid_select_art: "terminal/GridSelectArt.qml",
        meter_art: ({ grid_gauge: "terminal/GridGaugeArt.qml" }),
        signal_shape: "cells",
        bar_island_shape: "rect",
        bar_icon_set: "terminal",
        workspace_art: "brackets",
        bar_meeting_marker: "bracket_tag",
        wait_anim: "cursor",
        done_anim: "ok_stamp",
        dir_anim: "type",
        toast_head: "tab",
        weather_header: "wttr",
        keeptabs_layout: "wttr",
        picker_skin: "tmux",
        picker_hint_keys: "123456789",
        // tmux's pane borders: the active pane's line and the inactive ones, from the palette.
        screen_frame_only: "square",
        open_effect: "print",
        screen_frame_panes: { active: t.theme_primary, inactive: t.fg_muted }
    };
}
