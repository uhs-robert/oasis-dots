import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.settings

RowsSection {
    id: root

    section_keys: "r reset value · R reset all"
    footer_hint: "j/k move · " + root.layout_hint + "H/L change · r reset value · R reset all · h/Esc sections · q close"
    // One list under headings; a group the current style offers nothing in has no heading.
    rows: root.group_names.reduce((all, name) => {
        const defs = Style.settings.filter(def => root.group_of(def.key) === name);
        return defs.length === 0 ? all : all.concat([{ heading: name }], defs.map(def => root.row_for(def)));
    }, [])

    readonly property var group_names: ["Effects", "Frame & bar", "Skins", "Fonts"]
    // Which group each option sits in. Style.settings_for offers a different set per style; an option missing here
    // lands in Effects rather than vanishing.
    readonly property var group_keys: ({
            "Frame & bar": ["screen_frame", "corner_style", "bar_island_shape", "bar_island_opacity", "workspace_art", "bar_icon_set", "bar_meeting_marker"],
            "Skins": ["picker_skin", "overview_skin", "osd_layout", "weather_header", "grid_layout", "tray_layout", "open_effect", "keeptabs_layout", "done_anim", "wait_anim", "toast_enter", "dir_anim"],
            "Fonts": ["font_family", "bar_font_family", "font_size"]
        })

    function group_of(key) {
        for (const name in root.group_keys) {
            if (root.group_keys[name].indexOf(key) >= 0) return name;
        }
        return "Effects";
    }

    function number_values(def) {
        const out = [];
        const count = Math.round((def.max - def.min) / def.step);
        for (let i = 0; i <= count; i++) out.push(Math.round((def.min + i * def.step) * 1000) / 1000);
        const now = Style.option(def.key);
        if (out.indexOf(now) < 0) out.push(now);
        return out.sort((a, b) => a - b);
    }

    readonly property var notes: ({
            device_model: "Which handheld is drawn: Color uses the palette, Original the grey shell.",
            scanlines: "Faint horizontal lines over the bar, popups and notifications.",
            glow: "A soft glow around text and frames, the bar's too.",
            glow_tint: "How strongly the glow shows, from 0 to 1.",
            dither: "A dotted pattern over the bar and cards.",
            meter_bloom: "A blurred copy of each meter drawn behind it.",
            caret_blink: "Blink the text cursor in search and input fields.",
            fade_fills: "Selection and title fills fade out to the right.",
            controller_glyphs: "Draw keys whose face shows them (Enter, Tab, hjkl, arrows, [ ], o, x, a, b, y) as the console's buttons. Off keeps plain key caps.",
            snes_edition: "Super Famicom or SNES US colours for the buttons.",
            watch_colors: "Theme tints the watch from your palette. Classic is the fixed lock-skin green.",
            picker_skin: "Screenshot picker cursor, loupe and targets, from any style, in your palette. Reticle also draws the toolbar and the click hints.",
            overview_skin: "Overview extras: Night Vision's counter, tint and lock-on, MGS1 Scope's reticle, or Reticle's memory-card slots.",
            osd_layout: "Volume and brightness OSD. Health Bar also adds watch dials to Volume and Battery.",
            weather_header: "Weather header and Daily view, from any style, drawn in your palette.",
            grid_layout: "Start, calendar, volume, battery, system and Bluetooth popups, the power prompt and the tray, as boxed tiles in the style's own frame, fonts and palette. Style default keeps what the style draws; Lists keeps the plain lists. The calendar draws its card clock with the tiles. Console styles show the tiles instead of their own views while it is on.",
            tray_layout: "The tray popup as a list or as a grid of boxed icons, in the style's own frame look. Follow popup grid draws it wherever the Popup grid is on.",
            open_effect: "What plays over module popups and the which-key as they open. Lock-on contracts bracket marks, so it draws brackets only on styles with bracket ticks and is a content fade elsewhere. In a frame drawer the brackets sit on the two corners away from the bar and follow its cut.",
            keeptabs_layout: "KeepTabs Agents and Usage screens, from any style, drawn in your palette.",
            done_anim: "The keeptabs celebration when a session finishes, from any style.",
            wait_anim: "The keeptabs cue when a session waits on you, from any style.",
            toast_enter: "How notification toasts arrive, from any style. Window, HUD Light, Drift and Cell Slide also set how a toast leaves and makes room for a new one.",
            dir_anim: "How the bar's Directory module shows a new app or path, from any style.",
            screen_frame: "Bands in the bar's colour round the rest of the screen, joined to the bar. Window borders and gaps follow it; Settings > Style says whether a lone window sits flush against it.",
            corner_style: "The shape of the screen's corners, with the frame on or off: the frame's hole, popups, a floating strip's ends and Hyprland and Firefox window corners (Pixel's windows are chamfered). Firefox and yazi read it at start-up. With the frame off, window corners change once you pick one, or from the start on Oasis, Neovim, GoldenEye and Reticle.",
            bar_island_shape: "The outline of the bar's islands, one strip across the full bar, or a floating strip set in from the screen edge, from any style, drawn in your palette.",
            bar_island_opacity: "How see-through the bar islands' (or the strip's) backgrounds are; text, icons and borders stay solid.",
            workspace_art: "The bar's workspace indicator, from any style, drawn in your palette.",
            bar_icon_set: "The bar's icons, from any style: pixel art, vector or emoji icons where the set has drawn one, Nerd Font glyphs elsewhere.",
            bar_meeting_marker: "How the bar clock shows an upcoming or running meeting, from any style.",
            font_family: "Font for popups and most text. Each style has its own default.",
            bar_font_family: "Font for the bar. Each style has its own default.",
            font_size: "Base text size in pixels; other sizes scale from it."
        })

    readonly property string locked_note: "Set by Screen frame, which needs the full bar; your choice comes back when the frame is off."

    readonly property var look_titles: ({ style: "Style looks", generic: "Generic" })

    function row_for(def) {
        if (def.locked !== undefined) return root.locked_row(def);
        const kind = def.type;
        return {
            key: def.key,
            label: def.label,
            desc: root.notes[def.key] || "",
            values: () => kind === "bool" ? ["on", "off"] : kind === "choice" ? Style.ordered_choices(def.key, def.choices) : root.number_values(def),
            group: v => root.look_titles[Style.look_group(def.key, def.choices || [], v)] || "",
            text: v => def.labels ? def.labels[v] : def.percent ? Math.round(v * 100) + "%" : String(v),
            value: () => kind === "bool" ? (Style.option(def.key) ? "on" : "off") : Style.option(def.key),
            set: v => Style.set_option(def.key, kind === "bool" ? v === "on" : v)
        };
    }

    // Shows the fixed text and neither steps nor opens a list.
    function locked_row(def) {
        return {
            key: def.key,
            locked: true,
            label: def.label,
            desc: root.locked_note,
            keys: "",
            values: () => [def.locked],
            text: v => v,
            value: () => def.locked,
            set: v => {},
            cycle: false,
            pick: false
        };
    }

    onExtra_key: event => {
        if (event.key !== Qt.Key_R) return;
        const row = root.rows[root.cursor];
        if (event.modifiers & Qt.ShiftModifier) Style.reset_options();
        else if (row && !row.locked) Style.reset_option(row.key);
        event.accepted = true;
    }

    header: Text {
        Layout.fillWidth: true
        text: Style.label(Style.saved_name) + " options"
        color: root.st.text_dim
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
    }
}
