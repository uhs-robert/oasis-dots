.pragma library
.import QtQuick as QtQuick

// The Peak instrument look: one pale ink (fg_strong) at 22, 40 and 100 percent draws every line and
// label, one accent marks the active and the primary, and nothing is round, filled or shadowed.
// Chips, key caps and buttons are outlines. Share Tech Mono sets labels and numbers, Jura the titles.
// The layout and marker keys still name reticle's pieces until the Peak gauge pieces land; they are
// the only values shared with reticle, and reticle itself is not touched. The bar icon set and the
// wait and done cues are Peak's own (module_overrides).
function overrides(t, ctx) {
    const ink = t.fg_strong;
    const ink_40 = Qt.alpha(ink, 0.4);
    const ink_22 = Qt.alpha(ink, 0.22);
    const accent = t.theme_primary_strong;
    const accent_tint = Qt.alpha(accent, 0.14);
    return Object.assign({
        dir_anim: "scramble",
        screen_frame_corners: "square",
        text_muted: ink_40,
        text_dim: ink_40,
        text_fg: ink,
        text_strong: ink,
        text_primary: accent,
        text_accent: accent,
        font_family: "Share Tech Mono",
        font_size: t.popup_font_size + 1,
        title_font_family: "Jura",
        number_font: "Share Tech Mono",
        scale: 1.1,
        frame_color: t.bg_crust,
        frame_shade: t.bg_crust,
        shade_vertical: false,
        frame_radius: 0,
        frame_drop: 0,
        frame_border_width: 1,
        frame_border_color: ink_22,
        frame_pad: 12,
        accent_color: ink_40,
        accent_height: 1,
        frame_top_rule: true,
        hairline: ink_40,
        hairline_dim: ink_22,
        selection_bg: accent_tint,
        selection_rule: "transparent",
        fade_fills: false,
        caret_color: accent,
        caret_blink: false,
        row_cursor: "■",
        whichkey_arrow: "\u2192",
        tab_active_fg: accent,
        tab_fg: ink_40,
        tab_caps: true,
        key_fg: ink_40,
        key_border: ink_40,
        key_round: false,
        section_fg: ink_40,
        label_caps: true,
        label_spacing: 2,
        footer_fg: ink_40,
        footer_key_fg: accent,
        footer_rule_color: ink_22,
        meter_on: accent,
        meter_off: ink_22,
        meter_hot: t.theme_label,
        meter_radius: 0,
        tick_ruler: true,
        title_bg: "transparent",
        title_fg: ink,
        title_weight: QtQuick.Font.Medium,
        title_readout_fg: ink_40,
        chip_brackets: false,
        chip_active_bg: accent_tint,
        chip_active_fg: accent,
        chip_pick: accent,
        chip_outline: true,
        chip_fg: ink,
        chip_border: ink_40,
        pill_chips: false,
        card_layout: "peak",
        toggle_brackets: false,
        toggle_box: true,
        choice_brackets: true,
        row_rule: ink_22,
        toggle_on: accent,
        toggle_off: ink_40,
        marker_fill: false,
        osd_layout: "peak",
        weather_header: "peak",
        clock_layout: "card",
        keeptabs_layout: "peak",
        overview_skin: "peak",
        picker_skin: "peak",
        popup_layout: "peak",
        range_line: true,
        weather_icon_tint: accent,
        bar_font_family: "Share Tech Mono",
        bar_meeting_marker: "block_count",
        bar_font_size: t.font_size + 1,
        bar_letter_spacing: 0.5,
        bar_side_bg: t.bg_core,
        bar_center_bg: t.bg_core,
        bar_fg: ink,
        bar_clock_fg: ink,
        bar_border_color: ink_40,
        bar_workspace_focused: ink,
        bar_workspace_active: accent_tint,
        bar_workspace_idle: "transparent",
        bar_workspace_ring: ink_40,
        bar_hover_bg: accent_tint,
        bar_ticks: "transparent",
        // The bar: one continuous 40px strip with an ink-40 rule below, only the clock boxed.
        bar_island_shape: "full",
        bar_border_width: 1,
        bar_height: 40,
        bar_clock_border: ink_40,
        bar_window_chevron: false,
        bar_separator: "none",
        bar_clock_date_fg: ink_40,
        bar_height_vertical: 34,
        small: {
            frame_pad: 8
        }
    }, frame_overrides(ink, accent, accent_tint), workspace_overrides(), module_overrides(accent));
}

// The bar's workspaces: boxed app-icon cells, drawn by styles/peak/widgets/WorkspaceCells.qml in the
// bar_workspace_* colours above and the hairline and accent tokens.
function workspace_overrides() {
    return {
        workspace_art: "cells"
    };
}

// The popup frame, F1 of the reticle-frame board: 11px corner brackets on the faint hairline, a tinted
// title strip with the popup's index and a readout, dash-and-rule section labels, outlined tabs and a
// solid accent outline on the selected row. Applied over the keys above, so they win where both set one.
function frame_overrides(ink, accent, accent_tint) {
    return {
        frame_ticks: "brackets",
        frame_lockon: "contract",
        lockon_color: accent,
        selection_outline: "transparent",
        selection_solid: true,
        selection_border: accent,
        tab_active_bg: accent_tint,
        chip_active_border: accent,
        title_spacing: 2,
        tab_underline: "transparent",
        tab_rule: "transparent",
        tab_outline: Qt.alpha(ink, 0.4),
        section_rule: false,
        section_line: Qt.alpha(ink, 0.4),
        section_fade: "transparent",
        title_strip: Qt.alpha(accent, 0.18),
        title_close: false,
        title_index: ["start", "volume", "notifications", "weather", "media", "clock", "battery", "network", "bluetooth", "system", "updates", "tray", "keeptabs", "settings"],
        title_trail: "transparent",
        title_readout: "{code} · LINK"
    };
}

// The bar modules, variant C of the reticle-bar-modules board: the Peak icon set (solid accent blocks),
// each module in an outlined chip, the KeepTabs scan-line sweep for its wait and done cues and the scan line
// along the edge of a running item.
function module_overrides(accent) {
    return {
        bar_icon_set: "peak",
        bar_module_chip: true,
        bar_module_outline: false,
        wait_anim: "sweep",
        done_anim: "sweep",
        scan_line: true,
        scan_color: accent
    };
}
