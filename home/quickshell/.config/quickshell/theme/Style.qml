pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "../styles/goldeneye/Watch.js" as Watch
import "../styles/index.js" as Styles
import "../styles/IconSets.js" as IconSets
import "MarkerTokens.js" as MarkerTokens
import "OptionMigrations.js" as Migrations
import "FrameTokens.js" as FrameTokens

Singleton {
    id: root

    property string name: "oasis"
    // The saved choice; `name` differs from it only while the style picker previews.
    property string saved_name: "oasis"
    // Everyday styles, then consoles by release year, then sci-fi.
    readonly property var order: ["oasis", "modern", "neovim", "terminal", "crt", "nes", "gameboy", "snes", "ps1", "ff7", "goldeneye", "ps2", "tie", "halflife", "metroid", "reticle"]
    readonly property var names: root.order.filter(n => n in root.styles).concat(Object.keys(root.styles).filter(n => root.order.indexOf(n) < 0))
    // Picker skins any style can borrow (Theme options), drawn in the borrowing style's palette and fonts; "" is the plain look.
    readonly property var picker_skins: ["", "goldeneye", "nvimfloat", "scanvisor", "pokemon", "scope", "duckhunt", "materia", "tmux", "tvosd", "jrpg", "tiecomp", "scopeitem", "reticle"]
    // Overview treatments any style can borrow (Theme options); "" is the plain look.
    readonly property var overview_skins: ["", "goldeneye", "scope", "reticle"]
    // Workspace indicator arts any style can borrow (Theme options); "" is the style's own pills.
    readonly property var workspace_arts: ["", "dots", "diamonds", "squares", "lcd", "tubes", "materia", "doors", "constellation", "buffers", "party", "slimes", "qblock", "map", "slots", "ps2", "cells", "keycaps", "folders", "stacks", "slider", "swell", "spotlight", "tabs", "spines", "iris", "podium", "tide", "brackets", "capsules"]
    // The style whose pills each named set draws; the set is that style's native workspace_art.
    readonly property var workspace_pill_owners: ({ dots: "modern", capsules: "modern", diamonds: "tie", squares: "halflife" })
    // Pill tokens that are shape, not colour: "Pills" over a style with its own pill set or art resets them, and keeps the host's focused, active, idle and sheen colours and its ring, which is the only outline some styles (TIE, Game Boy) give a pill with no fill.
    readonly property var plain_pill_shape: ({
            bar_workspace_dot: "transparent",
            bar_workspace_shade: "transparent",
            bar_pill_height: 0,
            bar_pill_pad: 0,
            bar_workspace_gap: 0
        })
    // Bar island shapes any style without lualine can borrow (Theme options); "slant" is the plain look.
    readonly property var island_shapes: ["slant", "octagon", "watch", "window", "rect", "capsule", "visor", "chevron", "lean", "hex", "ticket", "tab", "pixel", "notch", "none", "underline", "brackets", "full", "strip"]
    // What a shape brings to a style that does not own it, in place of that style's own shape sizes: `sizes` copied from
    // the owner, a border at least `min_border` wide (in the palette's muted text colour where the host has none), and
    // with `fg_border` the host's bar_fg as its colour so a pixel window's outline shows on every palette. Never the
    // owner's colours. A shape without an owner is no style's own outline, though a style may still default to it (gameboy and snes use pixel).
    // `ends` is the corner profile (an IslandOutlines end_profile) the floating strip's plate takes when a style's own shape is this one.
    readonly property var island_shape_kits: ({
            slant: { ends: "round" },
            octagon: { min_border: 1, ends: "chamfer" },
            watch: { owner: "goldeneye", min_border: 1, ends: "chamfer" },
            window: { owner: "nes", min_border: 2, fg_border: true, ends: "pixel" },
            rect: { min_border: 1, ends: "rect" },
            capsule: { owner: "modern", sizes: ["bar_capsule", "bar_capsule_pad"], ends: "round" },
            visor: { owner: "metroid", ends: "chamfer" },
            chevron: { min_border: 1, ends: "chevron" },
            lean: { min_border: 1, ends: "lean" },
            hex: { min_border: 1, ends: "hex" },
            ticket: { min_border: 1, ends: "ticket" },
            tab: { min_border: 1, ends: "tab" },
            pixel: { min_border: 1, ends: "pixel" },
            notch: { min_border: 1, ends: "notch" },
            // No plate: the opacity row, dither and scanlines have nothing to act on (`filled: false`, see island_filled).
            none: { filled: false },
            underline: { filled: false, min_border: 2, fg_border: true },
            brackets: { filled: false, min_border: 1, fg_border: true },
            // One strip across the bar in place of the islands' plates (`strip`, see strip_shape); the border is its rim.
            full: { strip: true, min_border: 1 },
            // The strip as one plate set in from the screen edge and both sides, its ends drawn from strip_ends.
            // The insets are fixed here so leaving the shape drops them (plain_island_shape).
            strip: { strip: true, min_border: 1, set: { bar_strip_inset: 4, bar_strip_side: 18 } }
        })
    // Saved shapes renamed since, applied once to a theme_options.json older than version 2: "octagon" drew
    // the lugs and ticks that are "watch" now, so a bar saved with it keeps them.
    readonly property var renamed_island_shapes: ({ octagon: "watch" })
    // Styles renamed since, applied once to style.json, theme_options.json (version 6) and lock.json: Peak became Reticle.
    readonly property var renamed_styles: ({ peak: "reticle" })
    readonly property int options_version: 7
    // Shape sizes every kit resets before laying its own on, so leaving the capsule drops its inset.
    readonly property var plain_island_shape: ({ bar_capsule: 0, bar_capsule_pad: 0, bar_strip_inset: 0, bar_strip_side: 0 })
    // The corner profiles a style offers (Corners.js), the Corner style row's choices.
    readonly property var frame_corners: ["round", "chamfer", "pixel", "square"]
    // What every frame draws (FrameGeometry.frame_layout): `thickness` px bands on the edges the bar is not on and the
    // hole's corners of `radius`, in the profile corner_profile reads from the Corner style. The line round the hole
    // stays at the bar's border width (screen_frame_rim_color). `ornament` names extra drawing in the frame's ornament
    // slot, none so far.
    readonly property var plain_frame_kit: ({ radius: 12, thickness: 6, ornament: "" })
    // OSD layouts any style can borrow (Theme options); "" is the plain OSD. "watch" also brings the dial header to the Volume and Battery popups, which read the same token.
    readonly property var osd_layouts: ["", "hud", "rpg", "alert", "glow", "horizon", "tile", "watch", "reticle"]
    // Weather layouts any style can borrow; the header token picks the header and every Daily view that goes with it, so one choice cannot mismatch. watch, battle, scan and hev also reword the alert banner and the Alerts tab in their style's fiction, which comes along when borrowed.
    readonly property var weather_layouts: ["", "scope", "memcard", "mode7", "wttr", "towers", "pokedex", "status", "oasis", "hero", "lsp", "watch", "battle", "scan", "hev", "reticle", "bench"]
    // KeepTabs popup layouts any style can borrow, keyed apart from the weather layouts; "" is the plain lists.
    readonly property var keeptabs_layouts: ["", "battle", "mode7", "pokedex", "status", "memcard", "towers", "watch", "scan", "hev", "scope", "oasis", "wttr", "lsp", "hero", "reticle", "console"]
    // Tray popup layouts any style can borrow: "" follows grid_layout, "list" keeps the list, "grid" draws the icon grid in the style's own frame look.
    readonly property var tray_layouts: ["", "list", "grid"]
    // Open effects any style can borrow (Theme options); "" plays nothing. Each kind is a row of ui/frames/OpenEffects.js.
    readonly property var open_effects: ["", "lockon", "dither", "static", "sweep", "wipe", "rows", "motes", "mosaic", "band", "sync", "settle", "float", "vector", "scan", "shimmer", "print"]
    // Grid choices any style can borrow (Theme options): "" follows the style's popup_layout (the Reticle tiles), "list" keeps the lists, "grid" draws the tiles in the style's own frame look.
    readonly property var grid_layouts: ["", "list", "grid"]
    // Whether the tiled popups draw their tiles (FrameTokens.grid_on), and whether the tray draws its icon grid (FrameTokens.tray_grid_on, which follows it).
    readonly property bool grid: FrameTokens.grid_on(root.active.grid_layout, root.active.popup_layout)
    readonly property bool tray_grid: FrameTokens.tray_grid_on(root.active.tray_layout, root.grid)
    // Grid tile labels: tracked caps where the style sets label_caps (Reticle), the plain text where it does not.
    // grid_caps_scope narrows the caps to the labels (grid_cased) or widens them to every grid text (grid_all_cased);
    // the sub lines (grid_sub_cased) take them in between.
    readonly property bool grid_upper: root.label_caps || root.active.grid_caps
    readonly property real grid_spacing_resolved: root.grid_spacing > 0 ? root.grid_spacing : root.label_spacing
    readonly property real grid_tracking: root.grid_upper ? root.grid_spacing_resolved : 0
    readonly property bool grid_sub_upper: root.grid_upper && root.active.grid_caps_scope !== "labels"
    readonly property real grid_sub_tracking: root.grid_sub_upper ? root.grid_spacing_resolved : 0
    readonly property bool grid_all_upper: root.grid_upper && root.active.grid_caps_scope === "all"
    function grid_cased(text) {
        return root.grid_upper ? String(text).toUpperCase() : String(text);
    }
    function grid_sub_cased(text) {
        return root.grid_sub_upper ? String(text).toUpperCase() : String(text);
    }
    function grid_all_cased(text) {
        return root.grid_all_upper ? String(text).toUpperCase() : String(text);
    }
    // A tiled popup's width: the style's own for it (grid_widths), else the reticle width `base` times grid_width_scale.
    function grid_width(popup, base) {
        const own = root.grid_widths[popup];
        return own > 0 ? own : Math.round(base * root.grid_width_scale);
    }
    // Keeptabs animations any style can borrow (Theme options), drawn in the bar's colours and fonts.
    readonly property var done_anims: ["hearts", "pixel", "lcd", "hev_pickup", "levelup", "fanfare", "item", "lock", "ring", "shooting_star", "sweep", "degauss", "check", "lsp", "ok_stamp"]
    readonly property var wait_anims: ["bubble", "cursor", "pressanykey", "advance", "hand", "alert", "rumble", "transmission", "scan", "comms", "ping", "hev_alert", "exclaim", "atb", "mirage", "sweep"]
    // Toast arrivals any style can borrow (Theme options); "" is the plain fade-in.
    readonly property var toast_enters: ["", "type", "mode7", "wobble", "bloom", "window", "hud", "drift", "cells"]
    // Directory module animations any style can borrow (Theme options); "fade" is the plain look.
    readonly property var dir_anims: ["fade", "slide", "type", "stepped", "flicker", "scramble", "wipe", "none"]
    // Pixel icon sets any style can borrow (Theme options); "" is the Nerd Font glyphs.
    readonly property var bar_icon_sets: [""].concat(IconSets.names)
    // Meeting markers any style can borrow (Theme options); "" is the dot.
    readonly property var bar_meeting_markers: MarkerTokens.tokens
    // What each borrowable choice draws, by row then value; the first value of each row is the plain look. Labels add the styles that draw it natively.
    readonly property var borrow_names: ({
            picker_skin: { "": "Crosshair", goldeneye: "Sniper Scope", nvimfloat: "Floating Window", scanvisor: "Scan Visor", pokemon: "Party Menu", scope: "MGS1 Scope", duckhunt: "Duck Hunt", materia: "Materia", tmux: "Tmux Panes", tvosd: "TV OSD", jrpg: "JRPG Menu", tiecomp: "Targeting Computer", scopeitem: "MGS2 Scope", reticle: "Reticle" },
            overview_skin: { "": "Plain", goldeneye: "Night Vision", scope: "MGS1 Scope", reticle: "Reticle" },
            workspace_art: { "": "Pills", dots: "Dots", diamonds: "Diamonds", squares: "Squares", lcd: "LCD Cells", tubes: "Picture Tubes", materia: "Materia", doors: "Doors", constellation: "Constellation", buffers: "Buffers", party: "Party", slimes: "Slime Party", qblock: "? Blocks", map: "World Map", slots: "Tactics Tiles", ps2: "Memory Cubes", cells: "Boxed Cells", keycaps: "Keycaps", folders: "Folders", stacks: "Stacks", slider: "Slider", swell: "Swell", spotlight: "Spotlight", tabs: "Tabs", spines: "Spines", iris: "Iris", podium: "Podium", tide: "Tide", brackets: "Bracket Keys", capsules: "Capsules" },
            osd_layout: { "": "Bar", hud: "HUD", rpg: "RPG", alert: "Alert Mark", glow: "Glow Ring", horizon: "Horizon", tile: "Tile", watch: "Health Bar", reticle: "Reticle" },
            weather_header: { "": "Plain", scope: "Targeting Scope", memcard: "Memory Card", mode7: "Mode 7", wttr: "wttr.in", towers: "Towers", pokedex: "Pokedex", status: "Status Screen", oasis: "Oasis", hero: "Hero", lsp: "LSP Hover", watch: "Watch", battle: "Battle", scan: "Scan Visor", hev: "HEV Suit", reticle: "Reticle", bench: "Bench" },
            grid_layout: { "": "Style default", list: "Lists", grid: "Grid" },
            tray_layout: { "": "Follow popup grid", list: "List", grid: "Grid" },
            open_effect: { "": "None", lockon: "Lock-on", dither: "Dither reveal", static: "Static", sweep: "Light sweep", wipe: "Scanline wipe", rows: "Dialog rows", motes: "Blue motes", mosaic: "Mosaic tiles", band: "Visor band", sync: "Rolling sync", settle: "Scale and blur settle", float: "Float open", vector: "Vector draw", scan: "Amber scan", shimmer: "Heat shimmer", print: "Print lines" },
            keeptabs_layout: { "": "Plain", battle: "Party", mode7: "Battle", pokedex: "Party", status: "Menu", memcard: "Condition Screen", towers: "Browser", watch: "Status Board", scan: "Logbook", hev: "Weapon Select", scope: "Targeting", oasis: "Caravan", wttr: "htop", lsp: "Trouble", hero: "Live Activities", reticle: "Reticle Saves", console: "Job Console" },
            done_anim: { hearts: "Hearts", pixel: "Pixel", lcd: "LCD", hev_pickup: "Health Pickup", levelup: "Level Up", fanfare: "Victory Fanfare", item: "Item Acquired", lock: "Target Lock", ring: "Ring Lock", shooting_star: "Shooting Star", sweep: "Scan Sweep", degauss: "Degauss", check: "Check Morph", lsp: "LSP Progress", ok_stamp: "[OK] Stamp" },
            wait_anim: { bubble: "Bubble", cursor: "Blinking Cursor", pressanykey: "Press Any Key", advance: "Text Advance", hand: "Pointing Hand", alert: "Alert", rumble: "Rumble", transmission: "Transmission", scan: "Scan", comms: "Comms", ping: "Radar Ping", hev_alert: "HEV Alert", exclaim: "Exclamation", atb: "ATB Gauge", mirage: "Mirage", sweep: "Scan Sweep" },
            bar_icon_set: { "": "Nerd Font", gameboy: "Game Boy", nes: "NES", snes: "SNES", ps1: "PS1", oasis: "Oasis", goldeneye: "GoldenEye", metroid: "Metroid", ff7: "FF7", crt: "CRT", ps2: "PS2", halflife: "Half-Life", tie: "TIE", reticle: "Reticle", modern: "Modern", terminal: "Terminal" },
            bar_meeting_marker: MarkerTokens.labels,
            bar_island_shape: { slant: "Slant", octagon: "Octagon", watch: "Watch", window: "Window", rect: "Rectangle", capsule: "Capsule", visor: "Visor", chevron: "Chevron", lean: "Lean", hex: "Hex", ticket: "Ticket", tab: "Tab", pixel: "Pixel", notch: "Notch", none: "None", underline: "Underline", brackets: "Brackets", full: "Full bar", strip: "Floating strip" },
            toast_enter: { "": "Fade", type: "Typewriter", mode7: "Mode 7", wobble: "Wobble", bloom: "Bloom", window: "Window", hud: "HUD Light", drift: "Drift", cells: "Cell Slide" },
            dir_anim: { fade: "Fade", slide: "Slide", type: "Typewriter", stepped: "Palette Fade", flicker: "Flicker", scramble: "Decode", wipe: "Scan Wipe", none: "Off" },
            corner_style: { round: "Round", chamfer: "Chamfer", pixel: "Pixel", square: "Square" }
        })
    readonly property var labels: ({ crt: "CRT", nes: "NES", snes: "SNES", gameboy: "Gameboy", goldeneye: "Goldeneye", ps1: "PSX", ff7: "FFVII", ps2: "PS2", halflife: "Half Life", tie: "Tie Fighter", modern: "Modern" })

    FileView {
        id: skin_index
        path: Qt.resolvedUrl("../features/lock/skins/index.json")
        blockLoading: true
        printErrors: false
    }

    // Per-skin metadata from features/lock/skins/index.json.
    readonly property var lock_skins: {
        try {
            return JSON.parse(skin_index.text());
        } catch (e) {
            return {};
        }
    }

    // Lock screens with no bar style of their own yet, name to label; never in `names`.
    readonly property var lock_only: {
        const out = {};
        for (const key of Object.keys(root.lock_skins)) if (root.lock_skins[key].lock_only) out[key] = root.lock_skins[key].label;
        return out;
    }
    readonly property var lock_only_names: Object.keys(root.lock_only)

    function label(style_name) {
        return root.labels[style_name] || root.lock_only[style_name] || style_name.charAt(0).toUpperCase() + style_name.slice(1);
    }

    readonly property var styles: Styles.build(Theme, root.version)

    // Quickshell only watches JS that QML imports directly, so edits to the style files reload the shell here.
    Instantiator {
        model: Styles.sources
        delegate: FileView {
            required property string modelData
            path: Qt.resolvedUrl("../styles/" + modelData)
            watchChanges: true
            printErrors: false
            onFileChanged: Quickshell.reload(false)
        }
    }

    readonly property var base_active: root.styles[root.name] || root.styles["oasis"]
    readonly property var active: root.chosen_tokens(root.name)
    // A style's tokens with its saved Theme options laid over them: what the shell draws once the style is applied.
    function chosen_tokens(style_name) {
        const base = root.styles[style_name] || root.styles["oasis"];
        const opts = root.theme_values[root.styles[style_name] ? style_name : "oasis"];
        const chosen = root.squared(root.with_options(base, opts || {}));
        // A frame's bar edge is the full strip, whatever shape is saved; the saved shape stays for when it goes.
        if (root.frame_kit_for(chosen) === null || !FrameTokens.forces_full_bar(chosen)) return chosen;
        return root.squared(root.with_options(base, Object.assign({}, opts, { bar_island_shape: "full" })));
    }
    // A square corner squares the popups and panels too, whatever corner radius the style draws them with. Every token
    // set `active` returns goes through it, the forced full bar included.
    function squared(tokens) {
        return FrameTokens.corner_of(tokens, root.frame_corners) === "square" && tokens.frame_radius !== 0 ? Object.assign({}, tokens, { frame_radius: 0 }) : tokens;
    }
    // The screen frame the shell draws, from `active` so the style picker previews it; null when there is none.
    readonly property var screen_frame_kit: root.frame_kit_for(root.active)
    readonly property bool screen_frame_on: root.screen_frame_kit !== null
    // The corner the style draws, frame on or off: the Corner style row's choice, else the style's natural corner.
    readonly property string corner_style: FrameTokens.corner_of(root.active, root.frame_corners)
    // Whether the corner counts as a choice (FrameTokens.corner_chosen; a picked natural corner is saved, see
    // drops_default): the strip's ends and the corner sent with the frame off wait for it.
    readonly property bool corner_style_chosen: FrameTokens.corner_chosen(root.active, root.frame_corners)
    // Whether the corner goes to Hyprland and the apps (FrameTokens.corner_applies): with the frame on, or where corner_style_chosen.
    readonly property bool corner_sent: FrameTokens.corner_applies(root.screen_frame_on, root.corner_style_chosen)
    function sync_mode(any_frame) {
        return FrameTokens.sync_mode(root.screen_frame_on, any_frame, root.corner_sent);
    }
    // The corner as asked for, always set: the hole and the drawers fit it to their room (Corners.fit), Hyprland
    // shapes windows to it (ScreenFrameSync) and the media well's plate takes it.
    readonly property var corner_profile: ({ corner: root.corner_style, radius: root.plain_frame_kit.radius, step: root.bar.screen_frame_step })
    // corner_profile where the frame is drawn, null where it is not.
    readonly property var screen_frame_profile: root.screen_frame_on ? root.corner_profile : null
    // A frame's rim and inset line, the whole line round the hole: in the bar's colours on the focused monitor, mixed
    // most of the way into the strip on the others, so the frame marks the focused screen the way Hyprland's active
    // border marks the focused window.
    function screen_frame_rim_color(focused) {
        return FrameTokens.rim_color(root.active.screen_frame_panes, focused, root.bar_border_color, root.frame_dimmed(root.bar_border_color));
    }
    // The rim's width, drawn by ScreenFrame and sent to Hyprland as its border size, so the two cannot drift.
    readonly property int screen_frame_rim_width: FrameTokens.rim_width(root.active.screen_frame_panes, root.bar_border_width)
    function screen_frame_inset_color(focused) {
        return focused ? root.bar_inset_color : root.frame_dimmed(root.bar_inset_color);
    }
    function frame_dimmed(c) {
        return c.a > 0 ? Qt.tint(root.strip_color, Qt.alpha(c, c.a * 0.4)) : c;
    }

    // The frame kit a token set asks for, or null when a style opts out.
    function frame_kit_for(tokens) {
        if (!FrameTokens.offered(tokens)) return null;
        return FrameTokens.frame_on(tokens) ? root.plain_frame_kit : null;
    }
    // Small popups read this token set; it is the singleton itself unless the style has a `small` block.
    readonly property var small: root.active.small ? root.resolve(Object.assign({}, root.active, root.active.small, root.corner_style === "square" ? { frame_radius: 0 } : {})) : root

    // The token set for an item: small inside a popup whose size_class is small, else this singleton.
    function for_item(item) {
        for (let p = item; p; p = p.parent) {
            if (p.size_class !== undefined) return p.size_class === "small" ? root.small : root;
        }
        return root;
    }

    // A raw style object with its colors typed and its derived tokens filled, like the properties below.
    function resolve(d) {
        const o = {};
        for (const k in d) {
            const v = d[k];
            o[k] = typeof v === "string" && (v === "transparent" || v.startsWith("#")) ? Qt.tint(v, "transparent") : v;
        }
        o.title_font_family = o.title_font_family || o.font_family;
        o.number_font = o.number_font || o.font_family;
        o.label_font_family = o.label_font_family || o.font_family;
        o.mono_font = o.mono_font || o.font_family;
        o.custom_frame = o.frame_octagon > 0 || o.slant_frame;
        o.inset_pad = o.frame_inset_width > 0 ? o.frame_border_width + o.frame_inset_gap + o.frame_inset_width : o.frame_pad;
        o.fs = k => o.font_size + (o.type_scale && o.type_scale[k] !== undefined ? o.type_scale[k] : k);
        return o;
    }

    // A bar island fill at the Island opacity option; every fill layer goes through it, never content, borders or ticks.
    // Fills fade one by one, so translucent fills must not overlap: islands_translucent switches to geometry that never
    // fills a pixel twice, and at 1 the overlapping opaque geometry, which hides fractional-scaling seams, is kept.
    function island_fill(c) {
        // A kit token can arrive as a bare name such as "transparent", whose .a is undefined and would make the alpha nan.
        return Qt.alpha(c, Qt.color(c).a * root.bar_island_opacity);
    }
    readonly property bool islands_translucent: root.bar_island_opacity < 1

    // A text size as font_size plus an offset, through the style's type_scale.
    function fs(k) {
        const v = root.type_scale[k];
        return root.font_size + (v !== undefined ? v : k);
    }

    // The four pixel-art shades (Pokemon picker skin, party workspaces): the style's own, else the host palette dark to light (the other shade consumers treat transparent as off, so the token itself stays unset).
    readonly property var pixel_shades: root.shade_0.a > 0 ? [root.shade_0, root.shade_1, root.shade_2, root.shade_3] : [Theme.bg_mantle, Theme.fg_muted, Theme.fg_dim, Theme.fg_strong]

    // Materia colours the workspace slots and the weather status panel read: the style's own roles over palette ones (the other materia consumers treat a missing role as "no orb", so the token itself stays empty).
    readonly property var materia_palette: Object.assign({
        alert: Theme.theme_label,
        clear: Theme.theme_secondary,
        cloud: Theme.theme_primary_light,
        rain: Theme.info,
        storm: Theme.theme_label,
        snow: Theme.fg_strong,
        fog: Theme.fg_dim,
        days: { red: Theme.theme_label, green: Theme.ok, purple: Theme.magenta, blue: Theme.info, yellow: Theme.theme_secondary }
    }, root.materia)

    // Toggled by the open popup's blink timer; the caret is solid whenever it rests true.
    property bool caret_phase: true

    // The old home of the cava line choice, read once by MediaSettings to carry it over; never written any more.
    property bool cava_line: true
    // Whether a lone window sits flush against the screen frame (Settings > Style); only the frame uses it, and only
    // while one is drawn (ScreenFrameSync). Saved in style.json.
    property bool flush_single: true
    readonly property var bar: root.active

    // BEGIN generated: scripts/gen-style-exports writes these lines from StyleSchema.js
    readonly property var pal: root.active.pal
    readonly property var wk: root.active.wk
    readonly property string watch_mode: (root.theme_values.goldeneye || {}).watch_colors || "Theme"
    readonly property color text_muted: root.active.text_muted
    readonly property color text_dim: root.active.text_dim
    readonly property color text_fg: root.active.text_fg
    readonly property color text_strong: root.active.text_strong
    readonly property color text_primary: root.active.text_primary
    readonly property color text_accent: root.active.text_accent
    readonly property string font_family: root.active.font_family
    readonly property int font_size: root.active.font_size
    readonly property real wrap_leading: root.active.wrap_leading
    readonly property string number_font: root.active.number_font !== "" ? root.active.number_font : root.font_family
    readonly property bool number_segmented: root.active.number_segmented
    readonly property string title_font_family: root.active.title_font_family || root.font_family
    readonly property bool rounded: root.active.rounded
    readonly property bool frame_follows_island: root.active.frame_follows_island
    readonly property color frame_color: root.active.frame_color
    readonly property real frame_radius: root.active.frame_radius
    readonly property int frame_border_width: root.active.frame_border_width
    readonly property color frame_border_color: root.active.frame_border_color
    readonly property real frame_chamfer: root.active.frame_chamfer
    readonly property bool frame_visor: root.active.frame_visor
    readonly property int frame_inset_gap: root.active.frame_inset_gap
    readonly property int frame_inset_width: root.active.frame_inset_width
    readonly property color frame_inset_color: root.active.frame_inset_color
    readonly property int inset_pad: root.frame_inset_width > 0 ? root.frame_border_width + root.frame_inset_gap + root.frame_inset_width : root.active.frame_pad
    readonly property int frame_drop: root.active.frame_drop
    readonly property color lcd_top: root.active.lcd_top
    readonly property color lcd_bottom: root.active.lcd_bottom
    readonly property color lcd_scan: root.active.lcd_scan
    readonly property int lcd_margin: root.active.lcd_margin
    readonly property string frame_engraving: root.active.frame_engraving
    readonly property bool frame_watch: root.active.frame_watch
    readonly property string link_style: root.active.link_style
    readonly property string overview_skin: root.active.overview_skin
    readonly property bool toast_mission: root.active.toast_mission
    readonly property bool track_bars: root.active.track_bars
    readonly property string confirm_layout: root.active.confirm_layout
    readonly property color accent_color: root.active.accent_color
    readonly property int accent_height: root.active.accent_height
    readonly property bool accent_full_width: root.active.accent_full_width
    readonly property bool frame_top_rule: root.active.frame_top_rule
    readonly property color selection_bg: root.active.selection_bg
    readonly property bool selection_inverse: root.active.selection_inverse
    readonly property color selection_fg: root.active.selection_fg
    readonly property color caret_color: root.active.caret_color
    readonly property bool caret_blink: root.active.caret_blink
    readonly property color selection_outline: root.active.selection_outline
    readonly property color tab_active_bg: root.active.tab_active_bg
    readonly property color tab_active_fg: root.active.tab_active_fg
    readonly property color tab_fg: root.active.tab_fg
    readonly property bool tab_caps: root.active.tab_caps
    readonly property color tab_underline: root.active.tab_underline
    readonly property color key_bg: root.active.key_bg
    readonly property color key_fg: root.active.key_fg
    readonly property color key_border: root.active.key_border
    readonly property color section_fg: root.active.section_fg
    readonly property bool section_rule: root.active.section_rule
    readonly property bool label_caps: root.active.label_caps
    readonly property real label_spacing: root.active.label_spacing
    readonly property color section_line: root.active.section_line
    readonly property color section_fade: root.active.section_fade
    readonly property color footer_fg: root.active.footer_fg
    readonly property color footer_key_fg: root.active.footer_key_fg
    readonly property bool footer_rule: root.active.footer_rule
    readonly property color footer_rule_color: root.active.footer_rule_color
    readonly property color meter_on: root.active.meter_on
    readonly property color meter_off: root.active.meter_off
    readonly property color meter_hot: root.active.meter_hot
    readonly property real meter_radius: root.active.meter_radius
    readonly property color meter_outline: root.active.meter_outline
    readonly property real scale: root.active.scale
    readonly property real popup_min_width: root.active.popup_min_width
    readonly property real popup_min_width_right: root.active.popup_min_width_right
    readonly property bool show_title: root.active.show_title
    readonly property color title_bg: root.active.title_bg
    readonly property color title_fg: root.active.title_fg
    readonly property bool show_footer: root.active.show_footer
    readonly property bool footer_wrap: root.active.footer_wrap
    readonly property string row_cursor: root.active.row_cursor
    readonly property bool segmented_levels: root.active.segmented_levels
    readonly property bool tab_keys: root.active.tab_keys
    readonly property bool row_keys: root.active.row_keys
    readonly property bool boxed_cards: root.active.boxed_cards
    readonly property bool chip_brackets: root.active.chip_brackets
    readonly property color chip_active_bg: root.active.chip_active_bg
    readonly property color chip_active_fg: root.active.chip_active_fg
    readonly property color chip_pick: root.active.chip_pick
    readonly property bool chip_outline: root.active.chip_outline
    readonly property color chip_border: root.active.chip_border
    readonly property color card_edge: root.active.card_edge
    readonly property bool toggle_brackets: root.active.toggle_brackets
    readonly property string toggle_form: root.active.toggle_form
    readonly property bool choice_brackets: root.active.choice_brackets
    readonly property color row_rule: root.active.row_rule
    readonly property color toggle_on: root.active.toggle_on
    readonly property color toggle_off: root.active.toggle_off
    readonly property color toggle_off_selected: root.active.toggle_off_selected
    readonly property bool marker_fill: root.active.marker_fill
    readonly property bool selection_bar: root.active.selection_bar
    readonly property string title_prefix: root.active.title_prefix
    readonly property string title_suffix: root.active.title_suffix
    readonly property real title_spacing: root.active.title_spacing
    readonly property string title_readout: root.active.title_readout
    readonly property color title_readout_fg: root.active.title_readout_fg
    readonly property color chip_active_border: root.active.chip_active_border
    readonly property bool selection_solid: root.active.selection_solid
    readonly property bool title_close: root.active.title_close
    readonly property int title_readout_size: root.active.title_readout_size
    readonly property color title_rule: root.active.title_rule
    readonly property color frame_glow: root.active.frame_glow
    readonly property bool scanlines: root.active.scanlines
    readonly property color scanline_color: root.active.scanline_color
    readonly property bool scanline_clip: root.active.scanline_clip
    readonly property int scanline_period: root.active.scanline_period
    readonly property bool glow: root.active.glow
    readonly property color glow_color: root.active.glow_color
    readonly property real glow_tint: root.active.glow_tint
    readonly property color frame_shade: root.active.frame_shade
    readonly property bool shade_vertical: root.active.shade_vertical
    readonly property color dither: root.active.dither
    readonly property color text_shadow: root.active.text_shadow
    readonly property bool fade_fills: root.active.fade_fills
    readonly property color selection_border: root.active.selection_border
    readonly property color selection_glow: root.active.selection_glow
    readonly property color meter_shade: root.active.meter_shade
    readonly property real meter_slant: root.active.meter_slant
    readonly property bool meter_bloom: root.active.meter_bloom
    readonly property real chart_slant: root.active.chart_slant
    readonly property color chart_fill: root.active.chart_fill
    readonly property color weather_icon_tint: root.active.weather_icon_tint
    readonly property real corner_scale: root.active.corner_scale
    readonly property string mono_font: root.active.mono_font || root.font_family
    readonly property color selection_rule: root.active.selection_rule
    readonly property color tab_bg: root.active.tab_bg
    readonly property color chip_bg: root.active.chip_bg
    readonly property real meter_height: root.active.meter_height
    readonly property color footer_key_bg: root.active.footer_key_bg
    readonly property string footer_separator: root.active.footer_separator
    readonly property bool footer_rule_solid: root.active.footer_rule_solid
    readonly property string osd_layout: root.active.osd_layout
    readonly property string level_layout: root.active.level_layout
    readonly property string card_layout: root.active.card_layout
    readonly property string toast_head: root.active.toast_head
    readonly property string weather_header: root.active.weather_header
    readonly property string system_layout: root.active.system_layout
    readonly property string popup_layout: root.active.popup_layout
    readonly property string tray_layout: root.active.tray_layout
    readonly property string grid_layout: root.active.grid_layout
    readonly property bool grid_square: root.active.grid_square
    readonly property real grid_width_scale: root.active.grid_width_scale
    readonly property int grid_text_weight: root.active.grid_text_weight
    readonly property bool grid_caps: root.active.grid_caps
    readonly property bool grid_key_bold: root.active.grid_key_bold
    readonly property string grid_label_font: root.active.grid_label_font !== "" ? root.active.grid_label_font : root.number_font
    readonly property real grid_footer_size: root.active.grid_footer_size
    readonly property string grid_select_art: root.active.grid_select_art
    readonly property real grid_spacing: root.active.grid_spacing
    readonly property real grid_number_cap: root.active.grid_number_cap
    readonly property var grid_widths: root.active.grid_widths || ({})
    readonly property string grid_label_place: root.active.grid_label_place
    readonly property string grid_caps_scope: root.active.grid_caps_scope
    readonly property var grid_tile_art: root.active.grid_tile_art || ({})
    readonly property bool grid_icons: root.active.grid_icons
    readonly property string grid_clock_art: root.active.grid_clock_art
    readonly property string keeptabs_layout: root.active.keeptabs_layout
    readonly property string clock_layout: root.active.clock_layout
    readonly property string picker_skin: root.active.picker_skin
    readonly property color picker_hud: root.active.picker_hud
    readonly property string zoom_skin: root.active.zoom_skin
    readonly property string picker_hint_keys: ["nvimfloat", "tmux", "tvosd"].indexOf(root.active.picker_skin) >= 0 ? (root.active.picker_hint_keys || "123456789") : ""
    readonly property string bar_font_family: root.bar.bar_font_family
    readonly property int bar_font_size: root.bar.bar_font_size
    readonly property int bar_capitalization: root.bar.bar_caps ? Font.AllUppercase : Font.MixedCase
    readonly property real bar_letter_spacing: root.bar.bar_letter_spacing
    readonly property color bar_side_bg: root.bar.bar_side_bg
    readonly property color bar_center_bg: root.bar.bar_center_bg
    readonly property color bar_fg: root.bar.bar_fg
    readonly property color bar_fg_dim: root.bar.bar_fg_dim
    readonly property color bar_clock_bg: root.bar.bar_clock_bg
    readonly property color bar_clock_fg: root.bar.bar_clock_fg
    readonly property color bar_clock_date_fg: root.bar.bar_clock_date_fg
    readonly property color bar_clock_border: root.bar.bar_clock_border
    readonly property bool bar_window_chevron: root.bar.bar_window_chevron
    readonly property string bar_clock_font: root.bar.bar_clock_font || root.bar_font_family
    readonly property int bar_clock_size: root.bar.bar_clock_size
    readonly property int bar_glyph_size: root.bar.bar_glyph_size > 0 ? root.bar.bar_glyph_size : Theme.glyph_size
    readonly property int bar_badge_size: root.bar.bar_glyph_size > 0 ? Math.round(root.bar.bar_glyph_size * 0.62) : Math.max(6, root.bar_font_size - 3)
    readonly property int bar_border_width: root.bar.bar_border_width
    readonly property color bar_border_color: root.bar.bar_border_color
    readonly property bool bar_rounded: root.bar.bar_rounded
    readonly property color bar_workspace_focused: root.bar.bar_workspace_focused
    readonly property color bar_workspace_active: root.bar.bar_workspace_active
    readonly property color bar_workspace_idle: root.bar.bar_workspace_idle
    readonly property color bar_workspace_ring: root.bar.bar_workspace_ring
    readonly property int bar_inset_gap: root.bar.bar_inset_gap
    readonly property int bar_inset_width: root.bar.bar_inset_width
    readonly property color bar_inset_color: root.bar.bar_inset_color
    readonly property color bar_hover_bg: root.bar.bar_hover_bg
    readonly property color bar_glow_color: root.bar.bar_glow_color
    readonly property color bar_updates_body: root.bar.bar_updates_body
    readonly property color bar_updates_accent: root.bar.bar_updates_accent
    readonly property string done_anim: root.active.done_anim || "hearts"
    readonly property string wait_anim: root.active.wait_anim || "bubble"
    readonly property color bar_scanline_color: root.bar.bar_scanline_color
    readonly property string label_font_family: root.active.label_font_family || root.font_family
    readonly property real frame_octagon: root.active.frame_octagon
    readonly property color frame_struts: root.active.frame_struts
    readonly property bool custom_frame: root.frame_octagon > 0 || root.slant_frame
    readonly property real lcd_radius: root.active.lcd_radius
    readonly property color lcd_border: root.active.lcd_border
    readonly property color lcd_brackets: root.active.lcd_brackets
    readonly property color selection_brackets: root.active.selection_brackets
    readonly property color tab_brackets: root.active.tab_brackets
    readonly property color tab_rule: root.active.tab_rule
    readonly property color title_reticle: root.active.title_reticle
    readonly property color chart_outline: root.active.chart_outline
    readonly property color bar_clock_brackets: root.bar.bar_clock_brackets
    readonly property string bar_meeting_marker: root.bar.bar_meeting_marker
    readonly property bool bar_module_chip: root.bar.bar_module_chip
    readonly property bool bar_module_outline: root.bar.bar_module_outline
    readonly property string bar_icon_set: root.bar.bar_icon_set
    readonly property bool bar_meeting_separator: root.bar.bar_meeting_separator
    readonly property string bar_separator: root.bar.bar_separator
    readonly property color bar_tick_color: root.bar.bar_center_bg.hslLightness > 0.6 ? Theme.fg_core : Watch.white
    readonly property string bar_island_shape: root.bar.bar_island_shape
    readonly property bool screen_frame: root.bar.screen_frame
    readonly property string screen_frame_corners: root.bar.screen_frame_corners
    readonly property int screen_frame_step: root.bar.screen_frame_step
    readonly property real bar_island_opacity: root.bar.bar_island_opacity
    readonly property color hairline: root.active.hairline
    readonly property color hairline_dim: root.active.hairline_dim
    readonly property string frame_ticks: root.active.frame_ticks
    readonly property string open_effect: root.active.open_effect
    readonly property int lockon_ms: root.active.lockon_ms
    readonly property real lockon_arm_start: root.active.lockon_arm_start
    readonly property color lockon_color: root.active.lockon_color
    readonly property int lockon_content_delay: root.active.lockon_content_delay
    readonly property int lockon_content_ms: root.active.lockon_content_ms
    readonly property bool scan_line: root.active.scan_line
    readonly property color scan_color: root.active.scan_color
    readonly property int scan_ms: root.active.scan_ms
    readonly property real scan_length: root.active.scan_length
    readonly property bool tick_ruler: root.active.tick_ruler
    readonly property bool range_line: root.active.range_line
    readonly property bool key_round: root.active.key_round
    readonly property string snes_edition: root.active.snes_edition
    readonly property string key_cap: root.active.key_cap
    readonly property bool pill_chips: root.active.pill_chips
    readonly property int title_weight: root.active.title_weight
    readonly property color title_trail: root.active.title_trail
    readonly property color bar_ticks: root.bar.bar_ticks
    readonly property color title_strip: root.active.title_strip
    readonly property real caps_tracking: root.active.caps_tracking
    readonly property color tab_outline: root.active.tab_outline
    readonly property color shade_0: root.active.shade_0
    readonly property color shade_1: root.active.shade_1
    readonly property color shade_2: root.active.shade_2
    readonly property color shade_3: root.active.shade_3
    readonly property color pixel_border: root.active.pixel_border
    readonly property bool device_shell: root.active.device_shell
    readonly property string device_model: root.active.device_model
    readonly property var window_gradient: root.active.window_gradient
    readonly property string transport_shape: root.active.transport_shape
    readonly property var materia: root.active.materia
    readonly property bool hand_cursor: root.active.hand_cursor
    readonly property string signal_shape: root.active.signal_shape
    readonly property bool meter_solid: root.active.meter_solid
    readonly property string controller: root.active.controller
    readonly property bool controller_glyphs: root.active.controller_glyphs
    readonly property string reading_art: root.active.reading_art
    readonly property var meter_art: root.active.meter_art
    readonly property string dir_anim: root.active.dir_anim || "fade"
    readonly property string toast_enter: root.active.toast_enter
    readonly property string console_views: root.active.console_views
    readonly property string workspace_art: root.active.workspace_art
    readonly property bool slant_frame: root.active.slant_frame
    readonly property int slant_room: root.slant_frame ? 8 : 0
    readonly property bool footer_moon: root.active.footer_moon
    readonly property bool footer_compass: root.active.footer_compass
    readonly property color selection_edge: root.active.selection_edge
    readonly property bool chip_tabs: root.active.chip_tabs
    readonly property bool title_case: root.active.title_case
    readonly property int title_size: root.active.title_size
    readonly property int frame_float: root.active.frame_float
    readonly property color frame_shadow: root.active.frame_shadow
    readonly property color sheen: root.active.sheen
    readonly property color selection_shade: root.active.selection_shade
    readonly property color tab_well: root.active.tab_well
    readonly property color tab_active_shade: root.active.tab_active_shade
    readonly property bool tab_key_plain: root.active.tab_key_plain
    readonly property bool title_status: root.active.title_status
    readonly property color chip_fg: root.active.chip_fg
    readonly property int bar_capsule: root.bar.bar_capsule
    readonly property int bar_capsule_pad: root.bar.bar_capsule_pad
    readonly property int bar_strip_inset: root.bar.bar_strip_inset
    readonly property int bar_strip_side: root.bar.bar_strip_side
    readonly property int bar_height: root.bar.bar_height
    readonly property int bar_height_vertical: root.bar.bar_height_vertical
    readonly property int bar_module_gap: root.bar.bar_module_gap
    readonly property int bar_pill_height: root.bar.bar_pill_height
    readonly property int bar_pill_pad: root.bar.bar_pill_pad
    readonly property int bar_workspace_gap: root.bar.bar_workspace_gap
    readonly property color bar_workspace_shade: root.bar.bar_workspace_shade
    readonly property color bar_workspace_dot: root.bar.bar_workspace_dot
    readonly property string bar_clock_layout: root.bar.bar_clock_layout
    readonly property color bar_start_well: root.bar.bar_start_well
    readonly property bool border_title: root.active.border_title
    readonly property bool row_gutter: root.active.row_gutter
    readonly property color tab_marker: root.active.tab_marker
    readonly property bool section_fold: root.active.section_fold
    readonly property string footer_arrow: root.active.footer_arrow
    readonly property bool footer_italic: root.active.footer_italic
    readonly property int footer_size: root.active.footer_size
    readonly property int key_size: root.active.key_size
    readonly property string whichkey_arrow: root.active.whichkey_arrow
    readonly property int whichkey_size: root.active.whichkey_size
    readonly property var type_scale: root.active.type_scale || ({})
    readonly property real meter_gap: root.active.meter_gap
    readonly property string meter_palette: root.active.meter_palette
    readonly property bool bar_lualine: root.bar.bar_lualine
    readonly property int bar_text_style: root.bar.bar_text_raised ? Text.Raised : root.bar_glow_color.a > 0 ? Text.Outline : Text.Normal
    // END generated

    // A title as the token set `st` (this singleton when omitted) shows it: all-caps words of three letters or more recased under title_case.
    function title_text(text, st) {
        const t = text || "";
        return (st || root).title_case ? t.replace(/\b[A-Z]{3,}\b/g, w => w.charAt(0) + w.slice(1).toLowerCase()) : t;
    }

    // Corner radius for a shape that is rounded by `r` in the default look.
    function radius(r) {
        return root.rounded ? r * root.corner_scale : 0;
    }

    // Corner radius for a bar shape that is rounded by `r` in the default look.
    function bar_radius(r) {
        return root.bar_rounded ? r : 0;
    }

    // A layout size that grows with the style's larger type.
    function px(n) {
        return root.scale === 1 ? n : Math.round(n * root.scale);
    }

    function set(style_name) {
        const saved = root.save_choice(style_name);
        if (saved !== "") root.name = saved;
        return saved !== "";
    }

    // Saves the choice without changing the displayed style; returns the saved name, or "" if unknown.
    function save_choice(style_name) {
        if (style_name === "default") style_name = "oasis";
        if (!(style_name in root.styles)) {
            console.warn("Style: unknown style " + style_name);
            return "";
        }
        root.saved_name = style_name;
        root.save();
        return style_name;
    }

    // The lock screen's own style: "follow" for the active one, "simple" for the plain generic screen.
    property string lock_style: "follow"
    readonly property string lock_name: root.lock_style === "follow" ? root.name : root.lock_style
    // The lock skins' colour family.
    property string lock_tint: "primary"
    readonly property var lock_tints: ["primary", "secondary", "red", "orange", "yellow", "green", "cyan", "blue", "purple", "white", "classic"]
    // What the simple lock draws behind its card: the desktop pixelated, blurred, or nothing.
    property string lock_backdrop: "pixelate"
    readonly property var lock_backdrops: ["pixelate", "blur", "off"]
    // Lock skins with music play it only while this is on.
    property bool lock_music: true

    function valid_lock_style(style_name) {
        return style_name === "follow" || style_name === "simple" || root.lock_only_names.indexOf(style_name) >= 0 || (style_name in root.styles);
    }

    function set_lock_style(style_name) {
        if (!root.valid_lock_style(style_name)) return false;
        root.lock_style = style_name;
        root.save_lock();
        return true;
    }

    // A saved or requested tint under its current name, or "" when it names no tint. Tints.js keeps the same rename
    // for the greeter, which reads synced settings without this singleton.
    function lock_tint_named(tint) {
        const current = tint === "amber" ? "orange" : tint;
        return root.lock_tints.indexOf(current) >= 0 ? current : "";
    }

    function set_lock_tint(tint) {
        const current = root.lock_tint_named(tint);
        if (current === "") return false;
        root.lock_tint = current;
        root.save_lock();
        return true;
    }

    function set_lock_backdrop(mode) {
        if (root.lock_backdrops.indexOf(mode) < 0) return false;
        root.lock_backdrop = mode;
        root.save_lock();
        return true;
    }

    function set_lock_music(on) {
        root.lock_music = on;
        root.save_lock();
    }

    // Per-style option values by style then key, from theme_options.json; only values that differ from the style's own are kept.
    property var theme_values: ({})
    // The current style's option schema: [{ key, label, type, default, choices | min, max, step, percent }].
    readonly property var settings: root.settings_for(root.saved_name)
    readonly property var font_choices: {
        const seen = {};
        for (const n in root.styles) {
            if (root.styles[n].font_family) seen[root.styles[n].font_family] = true;
            if (root.styles[n].bar_font_family) seen[root.styles[n].bar_font_family] = true;
        }
        return Object.keys(seen).sort();
    }


    function borrow_labels(key, choices) {
        const out = {};
        choices.forEach((v, i) => {
            const name = root.borrow_names[key][v];
            // The corner style's values are plain corner names: no style owns a corner, so none is listed beside it.
            // Most styles draw the Popup grid's Grid, so naming them says nothing.
            const owners = i === 0 || key === "corner_style" || key === "grid_layout" ? "" : root.names.filter(n => root.styles[n][key] === v).map(n => root.label(n)).join(", ");
            out[v] = owners === "" || owners === name ? name : name + " (" + owners + ")";
        });
        return out;
    }

    // Looks drawn for a style that does not default to them, by row; no token records that.
    readonly property var made_for_style: ({ workspace_art: ["dots", "qblock"] })
    // Borrowing rows listed as one group: their values are ways of drawing, not one style's look.
    readonly property var ungrouped_rows: ["grid_layout", "tray_layout", "corner_style"]

    // "style" or "generic" for a value of a grouped row, "" on any other row. choices[0] is the plain look, generic even where styles default to it.
    function look_group(key, choices, value) {
        if (!root.borrow_names[key] || root.ungrouped_rows.indexOf(key) >= 0) return "";
        if (value === choices[0]) return "generic";
        const made = (root.made_for_style[key] || []).indexOf(value) >= 0;
        return made || root.names.some(n => root.styles[n][key] === value) ? "style" : "generic";
    }

    // The order a row's values are listed and stepped in: style looks, the current style's own first, then the rest.
    // Only the shown order; the source arrays stay as they are, since their first entry is the plain look.
    function ordered_choices(key, choices) {
        const own = (root.styles[root.saved_name] || {})[key];
        const looks = choices.filter(v => root.look_group(key, choices, v) === "style");
        return looks.filter(v => v === own).concat(looks.filter(v => v !== own), choices.filter(v => looks.indexOf(v) < 0));
    }

    // `all_rows` keeps rows hidden by another option (the opacity under a fill-less shape), so loading never drops their saved values.
    function settings_for(style_name, all_rows) {
        const b = root.styles[style_name];
        if (!b) return [];
        const out = [];
        const flag = (key, label) => out.push({ key: key, label: label, type: "bool", default: true });
        if (b.models) out.push({ key: "device_model", label: "Model", type: "choice", default: b.device_model, choices: Object.keys(b.model_labels), labels: b.model_labels });
        if (b.scanlines === true || (b.scanline_color !== undefined && Qt.color(b.scanline_color).a > 0)) out.push({ key: "scanlines", label: "Scanlines", type: "bool", default: b.scanlines === true });
        if (b.glow === true) {
            flag("glow", "Glow");
            out.push({ key: "glow_tint", label: "Glow strength", type: "number", default: b.glow_tint, min: 0, max: 1, step: 0.05 });
        }
        if (b.dither !== undefined && Qt.color(b.dither).a > 0) flag("dither", "Dither");
        if (b.meter_bloom === true) flag("meter_bloom", "Meter bloom");
        if (b.caret_blink === true) flag("caret_blink", "Caret blink");
        if (b.fade_fills === true) flag("fade_fills", "Fade fills");
        if (b.controller) flag("controller_glyphs", "Controller glyphs");
        if (b.watch_classic) out.push({ key: "watch_colors", label: "Watch colours", type: "choice", default: "Theme", choices: ["Theme", "Classic"] });
        out.push({ key: "picker_skin", label: "Picker skin", type: "choice", default: b.picker_skin || "", choices: root.picker_skins, labels: root.borrow_labels("picker_skin", root.picker_skins) });
        out.push({ key: "overview_skin", label: "Overview skin", type: "choice", default: b.overview_skin || "", choices: root.overview_skins, labels: root.borrow_labels("overview_skin", root.overview_skins) });
        out.push({ key: "osd_layout", label: "OSD layout", type: "choice", default: b.osd_layout || "", choices: root.osd_layouts, labels: root.borrow_labels("osd_layout", root.osd_layouts) });
        out.push({ key: "weather_header", label: "Weather layout", type: "choice", default: b.weather_header || "", choices: root.weather_layouts, labels: root.borrow_labels("weather_header", root.weather_layouts) });
        out.push({ key: "grid_layout", label: "Popup grid", type: "choice", default: b.grid_layout || "", choices: root.grid_layouts, labels: root.borrow_labels("grid_layout", root.grid_layouts) });
        out.push({ key: "tray_layout", label: "Tray layout", type: "choice", default: b.tray_layout || "", choices: root.tray_layouts, labels: root.borrow_labels("tray_layout", root.tray_layouts) });
        out.push({ key: "open_effect", label: "Open effect", type: "choice", default: b.open_effect || "", choices: root.open_effects, labels: root.borrow_labels("open_effect", root.open_effects) });
        out.push({ key: "keeptabs_layout", label: "KeepTabs layout", type: "choice", default: b.keeptabs_layout || "", choices: root.keeptabs_layouts, labels: root.borrow_labels("keeptabs_layout", root.keeptabs_layouts) });
        out.push({ key: "done_anim", label: "Done animation", type: "choice", default: b.done_anim || "hearts", choices: root.done_anims, labels: root.borrow_labels("done_anim", root.done_anims) });
        out.push({ key: "wait_anim", label: "Waiting animation", type: "choice", default: b.wait_anim || "bubble", choices: root.wait_anims, labels: root.borrow_labels("wait_anim", root.wait_anims) });
        out.push({ key: "toast_enter", label: "Toast arrival", type: "choice", default: b.toast_enter || "", choices: root.toast_enters, labels: root.borrow_labels("toast_enter", root.toast_enters) });
        out.push({ key: "dir_anim", label: "Directory animation", type: "choice", default: b.dir_anim || "fade", choices: root.dir_anims, labels: root.borrow_labels("dir_anim", root.dir_anims) });
        const saved = root.theme_values[style_name] || {};
        // Hiding is only presentation: with glyphs off the saved edition stays in theme_values.
        if (b.controller === "snes" && (all_rows || saved.controller_glyphs !== false)) out.push({ key: "snes_edition", label: "SNES edition", type: "choice", default: "Super Famicom", choices: ["Super Famicom", "SNES US"] });
        if (FrameTokens.offered(b)) out.push({ key: "screen_frame", label: "Screen frame", type: "bool", default: b.screen_frame === true });
        const corner_choices = FrameTokens.row_choices(b.screen_frame_only, root.frame_corners);
        out.push({ key: "corner_style", label: "Corner style", type: "choice", default: FrameTokens.natural_corner(b, root.frame_corners), choices: corner_choices, labels: root.borrow_labels("corner_style", corner_choices) });
        // `locked` is the text a row shows while another option fixes its value; the saved value stays underneath.
        const framed = root.frame_kit_for(Object.assign({}, b, saved)) !== null;
        if (!b.bar_lualine) out.push({ key: "bar_island_shape", label: "Island shape", type: "choice", default: b.bar_island_shape, choices: root.island_shapes, labels: root.borrow_labels("bar_island_shape", root.island_shapes), locked: framed ? "Full bar (frame)" : undefined });
        // The shape in force is the saved one (the full bar under a frame), so the row follows the choice live. Hiding is only presentation: the saved opacity stays in theme_values.
        const shape = framed ? "full" : saved.bar_island_shape || b.bar_island_shape;
        if (all_rows || b.bar_lualine || root.island_shape_filled(shape)) out.push({ key: "bar_island_opacity", label: "Island opacity", type: "number", default: b.bar_island_opacity, min: 0, max: 1, step: 0.05, percent: true });
        out.push({ key: "workspace_art", label: "Workspaces", type: "choice", default: b.workspace_art || "", choices: root.workspace_arts, labels: root.borrow_labels("workspace_art", root.workspace_arts) });
        out.push({ key: "bar_icon_set", label: "Icons", type: "choice", default: b.bar_icon_set || "", choices: root.bar_icon_sets, labels: root.borrow_labels("bar_icon_set", root.bar_icon_sets) });
        out.push({ key: "bar_meeting_marker", label: "Meeting marker", type: "choice", default: b.bar_meeting_marker || "", choices: root.bar_meeting_markers, labels: root.borrow_labels("bar_meeting_marker", root.bar_meeting_markers) });
        out.push({ key: "font_family", label: "Font", type: "choice", default: b.font_family, choices: root.font_choices });
        out.push({ key: "bar_font_family", label: "Bar font", type: "choice", default: b.bar_font_family, choices: root.font_choices });
        out.push({ key: "font_size", label: "Text size", type: "number", default: b.font_size, min: 8, max: 32, step: 1 });
        return out;
    }

    // The value of option `key` for the current style: the saved one, else the style's own.
    function option(key) {
        const def = root.settings.find(d => d.key === key);
        if (!def) return undefined;
        const saved = (root.theme_values[root.saved_name] || {})[key];
        return saved !== undefined ? saved : root.option_default(def);
    }

    // A bool row is on unless it says it defaults off (Screen frame, on a style that does not draw one).
    function option_default(def) {
        return def.type === "bool" ? def.default !== false : def.default;
    }

    // Whether a saved value is dropped for equalling the row's default. A Corner style is never: picking the natural
    // corner is still a pick, and only reset_option takes it back to untouched.
    function drops_default(def, value) {
        return def.key !== "corner_style" && value === root.option_default(def);
    }

    function set_option(key, value) {
        const def = root.settings.find(d => d.key === key);
        if (!def || !root.valid_option(def, value)) return false;
        const all = Object.assign({}, root.theme_values);
        const mine = Object.assign({}, all[root.saved_name] || {});
        if (root.drops_default(def, value)) delete mine[key];
        else mine[key] = value;
        if (Object.keys(mine).length > 0) all[root.saved_name] = mine;
        else delete all[root.saved_name];
        root.theme_values = all;
        root.save_options();
        return true;
    }

    function reset_option(key) {
        const mine = Object.assign({}, root.theme_values[root.saved_name] || {});
        if (!(key in mine)) return;
        delete mine[key];
        const all = Object.assign({}, root.theme_values);
        if (Object.keys(mine).length > 0) all[root.saved_name] = mine;
        else delete all[root.saved_name];
        root.theme_values = all;
        root.save_options();
    }

    function reset_options() {
        const all = Object.assign({}, root.theme_values);
        delete all[root.saved_name];
        root.theme_values = all;
        root.save_options();
    }

    function valid_option(def, value) {
        if (def.type === "bool") return typeof value === "boolean";
        if (def.type === "choice") return def.choices.indexOf(value) >= 0;
        return typeof value === "number" && isFinite(value) && value >= def.min && value <= def.max;
    }

    // A style's tokens with its picked model's and the saved option values laid over them; dither is a colour, so off blanks it, and glyphs off blanks the controller.
    function with_options(base, opts) {
        const o = Object.assign({}, base, base.models ? base.models[opts.device_model] : null);
        for (const k in opts) {
            if (k === "dither") o.dither = "transparent";
            else o[k] = opts[k];
        }
        if (o.watch_colors === "Classic" && o.watch_classic) Object.assign(o, o.watch_classic);
        if (o.controller_glyphs === false) o.controller = "";
        // The bar paints its own glow and scanline colours, not the flags. Glow is keyed on the saved switch: a style may
        // colour the bar's without offering one. Scanlines also reads the style's own default, which can be off with the
        // colour set; the base token, not the model's, so TIE small keeps its bar lines.
        if ((opts.scanlines ?? base.scanlines) === false) o.bar_scanline_color = "transparent";
        if (opts.glow === false) o.bar_glow_color = "transparent";
        // Saved only when it differs from the style's own, so the style's own shape never passes here.
        if (opts.bar_island_shape !== undefined) Object.assign(o, root.island_shape_tokens(opts.bar_island_shape, o));
        return o;
    }

    // False for the shapes that draw no plate, so nothing for the opacity row, dither or scanlines to act on; the full
    // bar is filled, its strip carrying them (island_plate). Lualine draws its own sections whatever the shape.
    readonly property bool island_filled: root.bar.bar_lualine || root.island_shape_filled(root.bar.bar_island_shape)
    // The bar draws one full-width strip (StripBackground) and the islands only hold the modules. The one predicate
    // for it: a later shape turns it on by giving its kit `strip: true`.
    readonly property bool strip_shape: !root.bar.bar_lualine && (root.island_shape_kits[root.bar.bar_island_shape] || {}).strip === true
    // The strip is a plate set in from the screen (bar_strip_inset and bar_strip_side) with shaped ends, not flush.
    readonly property bool strip_floats: root.strip_shape && root.bar.bar_strip_inset > 0
    // The plate's end profile: the Corner style where corner_style_chosen (square is the "rect" end), else the corners of the
    // style's own island shape, not the borrowed "strip" now chosen.
    readonly property string strip_ends: root.corner_style_chosen ? (root.corner_style === "square" ? "rect" : root.corner_style) : (root.island_shape_kits[root.base_active.bar_island_shape] || {}).ends || "round"
    // Whether each island draws its own plate: its shape has one and no strip carries it instead.
    readonly property bool island_plate: root.island_filled && !root.strip_shape
    // The strip's fill, which popups, tooltips and the submap tab hung from an island over it take too.
    readonly property color strip_color: root.bar.bar_side_bg
    function island_shape_filled(shape) {
        return (root.island_shape_kits[shape] || {}).filled !== false;
    }

    // The shape sizes `shape` lays over the bar tokens `host`, from island_shape_kits.
    function island_shape_tokens(shape, host) {
        const kit = root.island_shape_kits[shape] || {};
        const owner = root.styles[kit.owner] || {};
        const out = Object.assign({}, root.plain_island_shape);
        for (const k of kit.sizes || []) out[k] = owner[k];
        Object.assign(out, kit.set);
        if (kit.min_border) out.bar_border_width = Math.max(host.bar_border_width, kit.min_border);
        if (kit.fg_border) out.bar_border_color = host.bar_fg;
        // A borderless style's transparent border would hide the outline the min_border is there to show.
        else if (kit.min_border && Qt.color(host.bar_border_color).a === 0) out.bar_border_color = Theme.fg_muted;
        return out;
    }

    // `version` sits beside the style names; settings_for finds no style by that name, so loading skips it.
    function save_options() {
        options_file.setText(JSON.stringify(Object.assign({ version: root.options_version }, root.theme_values)));
    }

    function load_options(data) {
        const all = {};
        // Each migration runs only on a file older than the version that introduced it; a file stamped 2 chose its shape after the rename.
        const stored = data.version >= 0 ? data.version : 0;
        const renames_shapes = stored < 2;
        const reads_plain_frame = stored < 3;
        const reads_old_frame = stored < 4;
        const reads_glyph_modes = stored < 5;
        let migrated = false;
        if (stored < 6) {
            data = Migrations.peak_to_reticle(data);
            migrated = true;
        }
        const reads_popup_layout = stored < 7;
        if (reads_old_frame) {
            // Saved before the per-style flush key became one setting, so a file stamped 4 never overrides it.
            if (!Migrations.flush_from_styles(data)) root.carry_flush_off();
            migrated = true;
        }
        for (const style_name in data) {
            const base = root.styles[style_name];
            // `version` sits beside the style names, and a style since removed has no rows to check its values against.
            if (!base) continue;
            const saved = Object.assign({}, data[style_name]);
            if (reads_plain_frame && saved.screen_frame === "plain") {
                saved.screen_frame = Migrations.screen_frame_from_plain(saved.screen_frame_corners, base.screen_frame_corners, root.frame_corners);
            }
            if (reads_old_frame) {
                delete saved.screen_frame_flush;
                Object.assign(saved, Migrations.frame_to_bool(saved, root.frame_corners));
                if (typeof saved.screen_frame === "string") delete saved.screen_frame;
            }
            if (reads_glyph_modes) Object.assign(saved, Migrations.glyphs_to_bool(saved));
            if (reads_popup_layout) {
                Object.assign(saved, Migrations.popup_layout_to_grid(saved.popup_layout, base.popup_layout));
                migrated = true;
            }
            const mine = {};
            for (const def of root.settings_for(style_name, true)) {
                let v = saved[def.key];
                if (renames_shapes && def.key === "bar_island_shape" && root.renamed_island_shapes[v]) {
                    v = root.renamed_island_shapes[v];
                    migrated = true;
                }
                if (v !== undefined && root.valid_option(def, v) && !root.drops_default(def, v)) mine[def.key] = v;
            }
            if (Object.keys(mine).length > 0) all[style_name] = mine;
        }
        root.theme_values = all;
        // Written back at once so the stamped version keeps a later plain "octagon" from being renamed.
        if (migrated) root.save_options();
    }

    // Adopts a saved style name, under its current name if it was renamed, and writes the new name back once.
    function adopt_saved_style(saved) {
        const current = Migrations.renamed_style(saved, root.renamed_styles);
        if (typeof current !== "string" || !(current in root.styles)) return;
        root.name = current;
        root.saved_name = current;
        if (current !== saved) root.save();
    }

    function save() {
        state_file.setText(JSON.stringify({ style: root.saved_name, flush_single: root.flush_single }));
    }

    function save_lock() {
        lock_file.setText(JSON.stringify({ lock_style: root.lock_style, lock_tint: root.lock_tint, lock_backdrop: root.lock_backdrop, lock_music: root.lock_music }));
    }

    function load_lock(data) {
        const lock_style = Migrations.renamed_style(data.lock_style, root.renamed_styles);
        const lock_renamed = lock_style !== data.lock_style;
        if (typeof lock_style === "string" && root.valid_lock_style(lock_style)) root.lock_style = lock_style;
        if (root.lock_tint_named(data.lock_tint) !== "") root.lock_tint = root.lock_tint_named(data.lock_tint);
        if (root.lock_backdrops.indexOf(data.lock_backdrop) >= 0) root.lock_backdrop = data.lock_backdrop;
        root.lock_music = data.lock_music !== false;
        // After the other fields are read, so the file is written whole.
        if (lock_renamed && root.lock_style === lock_style) root.save_lock();
    }

    // The migration's off, kept until style.json has been read: save() writes the style name too, which is only
    // right once the saved one is loaded.
    property bool state_read: false
    // Set once each file's handler has read it (before any save, which must not block `loaded`), so `loaded` never turns true halfway through adopting the style.
    property bool state_done: false
    property bool options_done: false
    // Whether the saved style and its options have been read (or found missing or broken), so what the style says
    // about the screen frame and the corner is the owner's and not the defaults'. ScreenFrameSync waits for it.
    readonly property bool loaded: root.state_done && root.options_done
    property bool flush_unsaved: false
    function carry_flush_off() {
        root.flush_single = false;
        if (root.state_read) root.save();
        else root.flush_unsaved = true;
    }

    function set_flush_single(on) {
        root.flush_single = on;
        root.save();
    }

    function preview(style_name) {
        if (style_name in root.styles) root.name = style_name;
    }

    Process {
        id: ensure_state_dir
        command: ["mkdir", "-p", Paths.state_dir]
    }

    FileView {
        id: version_file
        path: Qt.resolvedUrl("../VERSION")
        blockLoading: true
        printErrors: false
    }

    // The optional VERSION file at the config root, as on the lock skin's header.
    readonly property string version: version_file.text().trim() || "0.0"

    FileView {
        id: state_file
        path: Paths.state_dir + "/style.json"
        printErrors: false
        blockLoading: true
        onLoaded: {
            root.state_read = true;
            try {
                const data = JSON.parse(text());
                const saved = data.style;
                root.cava_line = data.cava_line !== false;
                // Only ever turns it off: load_options may already have carried an older per-style off over.
                if (data.flush_single === false) root.flush_single = false;
                root.legacy_lock = data;
                root.adopt_saved_style(saved);
            } catch (e) {
                console.warn("Style: invalid style.json (" + e + ")");
            }
            root.state_done = true;
            if (root.flush_unsaved) root.save();
        }
        onLoadFailed: error => {
            root.state_read = true;
            root.state_done = true;
            if (root.flush_unsaved) root.save();
        }
    }

    property var legacy_lock: null

    FileView {
        id: options_file
        path: Paths.state_dir + "/theme_options.json"
        printErrors: false
        blockLoading: true
        onLoaded: {
            try {
                root.load_options(JSON.parse(text()));
            } catch (e) {
                console.warn("Style: invalid theme_options.json (" + e + ")");
            }
            root.options_done = true;
        }
        onLoadFailed: error => root.options_done = true
    }

    FileView {
        id: lock_file
        path: Paths.state_dir + "/lock.json"
        printErrors: false
        blockLoading: true
        onLoaded: {
            try {
                root.load_lock(JSON.parse(text()));
            } catch (e) {
                console.warn("Style: invalid lock.json (" + e + ")");
            }
        }
        onLoadFailed: error => {
            if (!root.legacy_lock) return;
            root.load_lock(root.legacy_lock);
            root.save_lock();
        }
    }

    Component.onCompleted: {
        ensure_state_dir.running = true;
        state_file.reload();
        lock_file.reload();
        options_file.reload();
    }
}
