import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.theme.transitions
import qs.services
import qs.features.bar
import qs.features.settings
import qs.features.osd
import qs.features.windows
import qs.features.audio
import "../GalleryMoves.js" as Moves

RowsSection {
    id: root

    readonly property var osd_edge_names: ({ opposite: "Opposite the bar", left: "Left edge", right: "Right edge" })
    // The palette card shows only on the Colors rows, and follows the open Palette list.
    readonly property bool on_colors: root.cursor_heading === "Colors"
    readonly property string card_name: root.on_colors && root.highlighted_value !== undefined ? root.highlighted_value : Palettes.current

    // The cursor is in the gallery beside the rows, entered from the Style row and left by Esc or h.
    property bool in_gallery: false
    property int gallery_cursor: 0
    readonly property int style_row: root.rows.findIndex(r => r.label === "Style")
    readonly property var style_names: Style.names
    readonly property string gallery_name: root.style_names[root.gallery_cursor] || ""
    readonly property var gallery_view: gallery_loader.item
    // Read by the popup: the help band over the gallery, tall enough for the palette card that shares it, and the
    // width the rows need, past which the docked panel takes the rest.
    readonly property real gallery_band: Math.max(Style.px(112), Math.ceil(card_col.implicitHeight) + 16)
    readonly property real wanted_width: {
        const font = wide_metrics.font;
        let label = 0, value = 0;
        for (const r of root.rows) {
            if (root.is_heading(r)) continue;
            const text = String(r.text(r.value()));
            label = Math.max(label, wide_metrics.advanceWidth(r.label));
            // As ChoiceRow dresses a value, the widest way it does.
            value = Math.max(value, wide_metrics.advanceWidth(root.st.toggle_brackets ? "[" + text.toUpperCase() + "]" : "‹ " + text + " ›"));
        }
        // Past the text: the gap between the columns, a toggle's chip and the row's own margins.
        return Math.ceil(label + value) + Style.px(100);
    }

    footer_hint: root.in_gallery ? "h/j/k/l move · Enter apply · h/Esc rows · q close" : "j/k move · " + root.layout_hint + "Enter list · h/Esc sections · q close"
    quiet_cursor: root.in_gallery
    search_rows: root.in_gallery ? root.style_names.map(n => Style.label(n)) : root.rows.map(r => root.is_heading(r) ? "" : r.label)
    search_cursor: root.in_gallery ? root.gallery_cursor : root.cursor
    description: {
        if (root.in_gallery) {
            const style = Style.styles[root.gallery_name];
            return "<b>" + Style.label(root.gallery_name) + "</b>&nbsp; " + (style ? style.blurb : "");
        }
        const row = root.described_row;
        if (!row || !row.desc) return "";
        return row.help ? row.desc + "\n\n" + row.help : row.desc;
    }
    description_keys: root.in_gallery ? "h/j/k/l move · Enter " + (root.gallery_name === Style.saved_name ? "applied" : "apply") + " · / filter · gg/G first, last · Esc rows" : root.keys_of(root.described_row)

    // The gallery draws its cards once the keys are on the Style row or in the gallery, however they got there.
    function want_cards() {
        if (root.gallery_view && root.live && (root.in_gallery || root.cursor === root.style_row)) root.gallery_view.wanted = true;
    }

    onIn_galleryChanged: root.want_cards()
    // Deferred: an old section id or a click moves the cursor on after entering the pane.
    onLiveChanged: {
        if (!root.live) root.in_gallery = false;
        else Qt.callLater(root.want_cards);
    }
    // A section made with the keys already in the pane, as by a click in the section list, may see no change of `live`.
    onGallery_viewChanged: Qt.callLater(root.want_cards)
    // A click on another row takes the keys back from the gallery.
    onCursorChanged: {
        if (root.cursor !== root.style_row) root.in_gallery = false;
        else root.want_cards();
    }
    onGallery_cursorChanged: if (root.in_gallery) ThemeAudio.play("cursor")

    function enter_gallery() {
        root.gallery_cursor = Math.max(0, root.style_names.indexOf(Style.saved_name));
        root.in_gallery = true;
    }

    // `settings back` over IPC: the gallery is one level under the rows, as for Esc.
    function step_back() {
        if (!root.in_gallery) return false;
        root.in_gallery = false;
        return true;
    }

    function apply_style(index) {
        const name = root.style_names[index];
        if (name === undefined) return;
        Transitions.commit(name);
        ThemeAudio.play("confirm");
    }

    function page_override(delta) {
        if (root.in_gallery) root.gallery_cursor = Moves.page(root.gallery_cursor, delta * (root.gallery_view ? root.gallery_view.half_page_rows : 1), root.gallery_view ? root.gallery_view.columns : 4, root.style_names.length);
        return root.in_gallery;
    }

    function search_select(index) {
        if (root.in_gallery) root.gallery_cursor = index;
        else root.cursor = index;
    }

    function jump(delta) {
        if (root.in_gallery) root.gallery_cursor = delta < 0 ? 0 : root.style_names.length - 1;
        else root.cursor = root.next_row(delta < 0 ? -1 : root.rows.length, delta < 0 ? 1 : -1);
    }

    onFirst_key: event => {
        if (!root.in_gallery) return;
        const shift = !!(event.modifiers & Qt.ShiftModifier);
        const moves = { [Qt.Key_H]: "h", [Qt.Key_J]: "j", [Qt.Key_K]: "k", [Qt.Key_L]: "l" };
        const move = moves[event.key];
        if (move !== undefined) {
            if (!shift) {
                const to = Moves.step(root.gallery_cursor, move, root.gallery_view ? root.gallery_view.columns : 4, root.style_names.length);
                if (to < 0) root.in_gallery = false;
                else root.gallery_cursor = to;
            }
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.apply_style(root.gallery_cursor);
        } else if (event.key === Qt.Key_Escape) {
            // A search query is cleared first, by the popup.
            if (root.popup && root.popup.search_query !== "") return;
            root.in_gallery = false;
        } else if (event.key !== Qt.Key_Space && event.key !== Qt.Key_BraceLeft && event.key !== Qt.Key_BraceRight) {
            return;
        }
        event.accepted = true;
    }

    FontMetrics {
        id: wide_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.font_size
    }

    // In the popup's panel, built only while Settings is open on this section. Held by a property, since a plain child
    // would join the rows' header.
    property Item gallery_loader_item: Loader {
        id: gallery_loader
        parent: root.popup && root.popup.gallery_host ? root.popup.gallery_host : null
        anchors.fill: parent
        active: !!root.popup && root.popup.is_open === true

        sourceComponent: StyleGallery {
            st: root.st
            names: root.style_names
            cursor: root.gallery_cursor
            focused: root.in_gallery && root.live
            active_name: Style.saved_name
            onPicked: index => {
                // An open palette list would keep the keys.
                root.hide_picker();
                root.focus_pane();
                root.cursor = root.style_row;
                root.gallery_cursor = index;
                root.in_gallery = true;
                root.apply_style(index);
            }
        }
    }
    rows: [
        { heading: "Style" },
        {
            label: "Style",
            desc: "The shell's look: fonts, frames, meters and sounds. Colors come from the palette.",
            keys: "l/Enter gallery",
            values: () => Style.names,
            text: v => Style.label(v),
            value: () => Style.saved_name,
            activate: () => root.enter_gallery(),
            chevron: true,
            cycle: false,
            pick: false
        },
        { heading: "Colors" },
        {
            label: "Palette",
            desc: "The Oasis palette for the shell, Hyprland and terminal apps. Applies at once.",
            values: () => Palettes.ready ? Palettes.names : [],
            text: v => Palettes.label(v) + (v === Palettes.current ? " (active)" : ""),
            value: () => Palettes.current,
            set: v => Palettes.apply(v),
            cycle: false
        },
        {
            label: "Sync Neovim",
            desc: "Switch Neovim's colorscheme along with the palette. Off leaves Neovim alone.",
            values: () => ["on", "off"],
            text: v => v,
            value: () => Palettes.nvim_sync ? "on" : "off",
            set: v => Palettes.set_nvim_sync(v === "on")
        },
        { heading: "Screen" },
        {
            label: "Flush single windows",
            desc: "A lone window sits flush against the screen frame. Off, it keeps the gaps and rounding of any other window. Applies to every style that has its Screen frame on (Theme options).",
            // Fixed while the style's frame is off: the setting does nothing then, and keeps its value for when it is on.
            values: () => Style.screen_frame_on ? ["on", "off"] : [Style.flush_single ? "on (needs the screen frame)" : "off (needs the screen frame)"],
            text: v => v,
            value: () => Style.screen_frame_on ? (Style.flush_single ? "on" : "off") : (Style.flush_single ? "on (needs the screen frame)" : "off (needs the screen frame)"),
            set: v => {
                if (Style.screen_frame_on) Style.set_flush_single(v === "on");
            },
            cycle: Style.screen_frame_on,
            pick: false
        },
        {
            label: "Hot corners",
            desc: "Moving the pointer into the top-left screen corner opens the workspace overview.",
            values: () => ["on", "off"],
            text: v => v,
            value: () => HotCornersSettings.enabled ? "on" : "off",
            set: v => HotCornersSettings.set_enabled(v === "on")
        },
        {
            label: "OSD edge",
            desc: "The screen edge the volume, brightness and voice OSD comes out of, on every monitor. On a side edge it sits centred, with the same panel as on top or bottom.",
            values: () => OsdSettings.choices.edge,
            text: v => root.osd_edge_names[v] || String(v),
            value: () => OsdSettings.edge,
            set: v => OsdSettings.set("edge", v)
        },
        { heading: "Workspaces" },
        {
            label: "Attention mark",
            desc: "A dot on a workspace whose window rang the terminal bell or asked for attention, until you focus that window or workspace or it closes. Reticle and Game Boy also show their urgent look. The marks do not survive a bar restart.",
            values: () => ["on", "off"],
            text: v => v,
            value: () => AttentionSettings.enabled ? "on" : "off",
            set: v => AttentionSettings.set_enabled(v === "on")
        },
        root.workspace_row("single_monitor", "One monitor", "Workspaces while only one monitor is connected. 10 gives every number key, 1 to 0, its own workspace."),
        root.workspace_row("per_monitor", "Several monitors", "Workspaces on each monitor while two or more are connected. With 5, monitor 1 has 1-5, monitor 2 has 6-10, and so on."),
        {
            label: "Hidden special workspaces",
            desc: "The bar lists a special workspace, such as the scratchpad, while it is hidden and has windows, in a dimmed color. Off, the bar lists it only while it is open.",
            values: () => ["on", "off"],
            text: v => v,
            value: () => BarSettings.hidden_specials ? "on" : "off",
            set: v => BarSettings.set_hidden_specials(v === "on")
        }
    ]

    readonly property string workspace_help: "Workspace numbers never change when you dock or undock: only the screen showing them does. Docking hands each workspace to the monitor whose range holds it, so with the defaults the laptop keeps 1-5 and 6-10 move to monitor 2. A workspace whose monitor is not connected waits on the first monitor and goes back when that monitor returns. Monitor order comes from the machine profile."

    // Fixed while the machine profile turns persistent workspaces off, like Flush single windows without the frame.
    function workspace_row(key, label, desc) {
        const off = "off (global workspaces)";
        return {
            label: label,
            desc: desc,
            help: root.workspace_help,
            values: () => WorkspaceSettings.enabled ? WorkspaceSettings.counts : [off],
            text: v => v === 10 ? "10 (keys 1-0)" : String(v),
            value: () => WorkspaceSettings.enabled ? WorkspaceSettings.value(key) : off,
            set: v => {
                if (WorkspaceSettings.enabled) WorkspaceSettings.set(key, v);
            },
            cycle: WorkspaceSettings.enabled,
            pick: WorkspaceSettings.enabled
        };
    }

    preview: Rectangle {
        id: card
        objectName: "card"
        visible: root.on_colors
        readonly property var c: Palettes.colors[root.card_name] || ({})
        Layout.fillWidth: true
        Layout.preferredHeight: card_col.implicitHeight + 16
        color: card.c.bg_core || "transparent"
        border.width: 1
        border.color: card.c.ui_border || "transparent"
        radius: Style.px(4)

        ColumnLayout {
            id: card_col
            anchors.fill: parent
            anchors.margins: 8
            spacing: 4

            Text {
                text: Palettes.label(root.card_name)
                color: card.c.theme_primary || "transparent"
                font.family: root.st.font_family
                font.pixelSize: root.st.font_size
            }

            Text {
                Layout.fillWidth: true
                text: "Body text and a <b>strong</b> word"
                textFormat: Text.RichText
                color: card.c.fg_core || "transparent"
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            // Flows, since the help column beside the rows is narrow.
            Flow {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: ["theme_primary", "theme_secondary", "theme_accent", "ok", "warning", "error", "info", "hint"]

                    Text {
                        required property string modelData
                        text: modelData.replace("theme_", "")
                        color: card.c[modelData] || "transparent"
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-3)
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 2

                Repeater {
                    model: Palettes.swatch_keys.concat(["yellow", "cyan", "bright_black", "bright_white"])

                    Rectangle {
                        required property string modelData
                        width: Style.px(14)
                        height: Style.px(10)
                        radius: 2
                        color: card.c[modelData] || "transparent"
                    }
                }
            }
        }
    }
}
