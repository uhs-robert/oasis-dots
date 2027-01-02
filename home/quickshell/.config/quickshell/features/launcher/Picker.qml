import QtQuick
import Quickshell
import qs.ui.grid
import qs.ui.menu
import qs.theme
import qs.styles.reticle.widgets as Reticle
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import qs.ui.scroll
import "../../ui/scroll/ScrollCue.js" as Cue
import "../../core/Fuzzy.js" as Fuzzy
import "BrowseLayout.js" as BrowseLayout

// The shared picker over Pickers.provider: docked at the bottom from IPC, or dropped from an island when opened with an
// anchor. A browse provider always drops from the center island, with a preview above a grid of cards.
Popup {
    id: root

    popup_name: "picker"
    size_class: "large"
    shell_allowed: false
    dock_bottom: root.held_anchor === null && !root.browse
    fit_island: !root.dock_bottom && !root.browse
    min_width: Pickers.island_min_width
    fit_shell_room: true
    anim_scale: 0.3
    // Settings' size: most of the screen's width up to a cap, and a fixed share of its height.
    preferred_width: root.browse ? (root.screen ? Math.min(root.screen.width * 0.9, Style.px(1600)) : Style.px(1200)) / Style.scale : Pickers.island_min_width
    title: root.provider ? root.provider.title.toUpperCase() : "PICKER"
    footer_hint: "Enter " + root.verb + root.nesting_hint + " · Esc normal · q close"
    // NORMAL mode spells out the provider's actions and the browse preview keys; with neither the frame shows its own "? help · q close".
    footer_override: root.insert ? "Enter " + root.verb + root.nesting_hint + " · Esc normal" : root.action_hint !== "" || root.browse ? "Enter " + root.verb + root.nesting_hint + (root.action_hint !== "" ? " · " + root.action_hint : "") + root.browse_hint + " · ? help · q close" : ""
    key_help: ["Enter " + root.verb, "Up/Down move", "Ctrl+j/k move"].concat(root.tab_help).concat(root.provider && root.provider.can_go_back ? ["Backspace on an empty search back"] : []).concat(root.tabs.length > 0 ? ["Ctrl+Tab/Ctrl+Shift+Tab tabs"] : []).concat(["Ctrl+u clear", "Esc normal mode", "j/k rows", "h/l columns", "0/$ row ends", "gg/G first/last", "i/a insert", "/ search"]).concat(root.browse ? ["=/+ bigger preview, past large to max", "- smaller preview", "p preview on/off", "v grid/list", "1-9 select the numbered item on screen (Enter opens)"] : []).concat(root.action_hint !== "" ? [root.action_hint] : []).concat(["q/Esc close"]).join(" · ")
    jumps_enabled: !root.insert
    cursor_state: root.selected
    tabs: root.provider ? root.provider.tabs : []

    // The Reticle look: an outlined search line, card slots and dash-and-rule group labels. Other styles keep the plain one.
    readonly property bool reticle_layout: Style.popup_layout === "reticle"
    readonly property bool styled: !!root.provider && root.provider.styled_surfaces
    readonly property var provider: Pickers.provider
    readonly property string verb: root.provider ? root.provider.verb : "open"
    readonly property string nesting_hint: !root.provider ? "" : root.provider.expands ? " · Tab expand" : root.provider.can_go_back ? " · Backspace back" : ""
    readonly property string action_hint: root.provider ? root.provider.actions.map(a => a.key + " " + a.desc).join(" · ") : ""
    readonly property bool is_open: Popups.open_name === "picker"
    readonly property bool browse: !!root.provider && root.provider.layout === "browse"
    readonly property string browse_hint: root.browse ? (root.has_alt_preview ? " · Tab " + (root.showing_alt ? "back" : root.provider.alt_preview_name) : "") + " · =/- p preview · v view · 1-9 pick" : ""
    // A browse picker leaves rows to hjkl, so Tab is free for its alternate preview.
    readonly property var tab_help: root.browse ? (root.has_alt_preview ? ["Tab/Shift+Tab preview or " + root.provider.alt_preview_name] : []) : [root.provider && root.provider.expands ? "Tab expand, Shift+Tab prev" : "Tab/Shift+Tab next/prev"]
    readonly property bool has_alt_preview: root.browse && root.provider.alt_preview !== null
    readonly property int columns: root.browse_list ? 1 : root.browse ? BrowseLayout.columns(list_area.width - 2 * root.cue_gutter, root.card_width, root.card_gap) : root.dock_bottom && root.provider ? Math.max(1, root.provider.columns) : 1
    readonly property real cell_height: Style.px(30)
    readonly property real card_gap: Style.px(8)
    readonly property real card_width: Style.px(root.provider ? root.provider.card_size.width : 280)
    readonly property real card_height: Style.px(root.provider ? root.provider.card_size.height : 112)
    readonly property real screen_height: root.screen ? root.screen.height : 1080
    readonly property real tabs_space: tab_rows.visible ? tab_rows.height + 8 : 0
    readonly property real anchored_height: root.tabs_space + query_bar.height + 8 + root.cell_height * Math.max(1, Math.min(10, root.results.length)) + detail.height + 6 + 24

    body_height: root.browse ? (root.screen ? Math.round(root.screen_height * 0.8) - root.header_height - root.footer_height : 600) : root.dock_bottom ? Math.round(root.screen_height * 0.4) - root.header_height - root.footer_height - root.drop_room : root.anchored_height

    // Preview size in the browse layout (BrowseLayout.sizes), reset to the provider's default on every open.
    // This, last_preview_size and browse_view start on the provider's defaults, not only from the open handler:
    // LazyPopup builds the picker before is_open turns true, so a "grid" start built a screen of cards (and decoded
    // their thumbnails) on every open only to swap them for rows.
    property string preview_size: BrowseLayout.size_of(root.provider ? root.provider.default_preview_size : "")
    // What p brings the preview back to.
    property string last_preview_size: BrowseLayout.size_of(root.provider ? root.provider.default_preview_size : "")
    // Tab swaps the provider's alt_preview in; every open starts on the selected item's preview.
    property bool alt_preview_shown: false
    readonly property bool showing_alt: root.has_alt_preview && root.alt_preview_shown
    // "grid" of cards or one-line "list" rows; v flips it, and every open starts on the provider's default_browse_view.
    property string browse_view: root.provider && root.provider.default_browse_view === "list" ? "list" : "grid"
    // Published so a provider can keep work only its cards need (TmuxProvider's pane tails) to the grid.
    Binding {
        target: Pickers
        property: "browse_view"
        value: root.browse_view
    }
    readonly property bool browse_list: root.browse && root.browse_view === "list"
    // At the max preview size the cards or rows are hidden, so the scroll cue and the number hints go too.
    readonly property bool items_hidden: root.browse && root.preview_size === "max"
    readonly property real list_row_height: Style.px(34)
    readonly property real browse_gap: root.browse_list ? Style.px(4) : root.card_gap
    readonly property real browse_cell_height: root.browse_list ? root.list_row_height + root.browse_gap : root.card_height + root.card_gap
    // The scroll cue's fade, and the room right of the cards for its caret.
    readonly property real cue_fade: Style.px(20)
    readonly property real cue_gutter: Style.px(16)
    // The cards or rows wholly on screen, which the 1-9 hints number; they renumber as the view scrolls.
    readonly property var shown_items: root.items_hidden ? { first: 0, end: 0 } : BrowseLayout.on_screen(root.browse_layout, browse_flick.contentY, browse_flick.height, root.browse_gap, root.browse_split.overflows ? root.cue_fade : 0)
    readonly property var browse_split: BrowseLayout.fit(list_area.height, body.height, root.preview_size, root.browse_cell_height, root.card_gap, root.browse_layout.height, root.cue_fade)
    readonly property real header_line_height: Style.px(28)
    // The browse view's lines: the provider's group headers, then its cards or rows a line at a time.
    readonly property var browse_layout: BrowseLayout.lines_of(root.browse ? root.group_runs(root.results) : [], root.columns, root.browse_cell_height, root.header_line_height)

    property string query: ""
    property int selected: 0
    property bool insert: true
    // { query, id } of each item Tab expanded, so going back restores the search and the row.
    property var expanded_from: []

    // An item glyph's font when the item names none.
    readonly property string glyph_font: root.provider && root.provider.glyph_font !== "" ? root.provider.glyph_font : root.st.font_family
    // Characters in the widest row number, so the labels of a list line up.
    readonly property int ordinal_chars: (root.provider ? root.provider.items : []).reduce((n, i) => Math.max(n, String(i.ordinal || "").length), 0)
    readonly property var results: root.gathered(root.rank(root.provider ? root.provider.items : [], root.query))
    readonly property var selected_item: root.results.length > 0 ? root.results[Math.min(root.selected, root.results.length - 1)].item : null

    property string ranked_query: ""
    property var shown_results: []

    // A new query starts over, and so does a first list that arrives after the open (the provider's initial_index
    // applies to it); new items under the same query keep the selected item, or its row once it is gone.
    onResultsChanged: {
        root.sync_slots();
        const old = root.shown_results[root.selected];
        const was_empty = root.shown_results.length === 0;
        root.shown_results = root.results;
        if (root.query !== root.ranked_query || was_empty) {
            root.ranked_query = root.query;
            root.selected = root.first_index();
            root.scroll_to_start();
            return;
        }
        const same = old ? root.results.findIndex(r => r.item.id === old.item.id) : -1;
        root.selected = same >= 0 ? same : Math.max(0, Math.min(root.selected, root.results.length - 1));
    }
    onSelectedChanged: root.reveal_selected()
    onJump_first: root.selected = 0
    onJump_last: root.selected = Math.max(0, root.results.length - 1)

    // Reset once hidden so an open finds the empty-query results already laid out.
    onVisibleChanged: if (!visible) root.reset()
    onIs_openChanged: if (is_open) {
        const recalled = root.provider ? TypingSettings.recall("picker:" + root.provider.name) : "";
        if (root.provider) root.current_tab = root.provider.tab;
        const preview_size = BrowseLayout.size_of(root.provider ? root.provider.default_preview_size : "");
        root.preview_size = preview_size;
        root.last_preview_size = preview_size;
        root.browse_view = root.provider && root.provider.default_browse_view === "list" ? "list" : "grid";
        root.alt_preview_shown = false;
        root.reset();
        query_input.text = recalled;
        // Reads Popups.open_anchor, not dock_bottom: held_anchor may still be stale when this handler runs first.
        // A browse picker has an anchor even when opened from a keybind, so it always takes the keybind start mode.
        const opened_by_key = Popups.open_anchor === null || root.browse;
        const mode_insert = opened_by_key ? TypingSettings.docked_starts_insert(root.provider) : TypingSettings.starts_insert;
        root.set_insert(mode_insert && (!root.provider || root.provider.starts_insert));
    }
    Component.onCompleted: {
        root.sync_slots();
        root.sync_lines();
    }
    onBrowse_layoutChanged: {
        root.sync_lines();
        // A layout that shrank under the view (a closed tab, fewer columns) would leave it scrolled past its end.
        Qt.callLater(root.reveal_selected);
    }

    onCurrent_tabChanged: if (root.provider && root.provider.tab !== root.current_tab) {
        root.provider.select_tab(root.current_tab);
        root.selected = 0;
        root.scroll_to_start();
    }

    Connections {
        target: root.provider

        function onTabChanged() {
            root.current_tab = root.provider.tab;
        }

        function onExpand_requested(item) {
            root.expand_item(item);
        }
    }

    Connections {
        target: Pickers

        function onStep_requested(delta) {
            root.step(delta);
        }
    }

    function reset() {
        root.expanded_from = [];
        query_input.text = "";
        root.selected = root.first_index();
        root.scroll_to_start();
    }

    function scroll_to_start() {
        grid.positionViewAtBeginning();
        browse_flick.contentY = 0;
    }

    function first_index() {
        if (root.query !== "" || !root.provider) return 0;
        return Math.max(0, Math.min(root.provider.initial_index, root.results.length - 1));
    }

    // One row per result, grown or shrunk at the tail, so delegates outlive a new ranking and just rebind.
    function sync_slots() {
        const n = root.results.length;
        if (slots.count > n) {
            slots.remove(n, slots.count - n);
        } else if (slots.count < n) {
            const add = [];
            for (let i = slots.count; i < n; i++) add.push({ slot: i });
            slots.append(add);
        }
    }

    // The browse view's lines, kept the same way.
    function sync_lines() {
        const n = root.browse_layout.lines.length;
        if (line_slots.count > n) {
            line_slots.remove(n, line_slots.count - n);
        } else if (line_slots.count < n) {
            const add = [];
            for (let i = line_slots.count; i < n; i++) add.push({ slot: i });
            line_slots.append(add);
        }
    }

    // [{ first, count, title }] over the results: one untitled group, or the provider's groups with their headers.
    function group_runs(results) {
        const p = root.provider;
        if (!p || !p.grouped) return [{ first: 0, count: results.length, title: "" }];
        return BrowseLayout.runs_of(results.map(r => p.group_of(r.item))).map(run => ({
            first: run.first,
            count: run.count,
            title: p.group_title(run.key, results.slice(run.first, run.first + run.count).map(r => r.item))
        }));
    }

    // A grouped provider's results gather by group, so a search ranks inside each group instead of mixing them. With no
    // query the groups keep the order they first appear in its items; while searching, the group holding the best match
    // comes first (results arrive best first), or a weak match in an early window would sit above the exact one.
    function gathered(results) {
        const p = root.provider;
        if (!p || !p.grouped || !root.browse) return results;
        const order = {};
        let groups = 0;
        const source = Fuzzy.terms_of(root.query).length > 0 ? results.map(r => r.item) : p.items;
        for (const item of source) {
            const key = String(p.group_of(item));
            if (!(key in order)) order[key] = groups++;
        }
        const buckets = [];
        for (const r of results) {
            const at = order[String(p.group_of(r.item))];
            (buckets[at] = buckets[at] || []).push(r);
        }
        return [].concat(...buckets.filter(b => !!b));
    }

    function rank(items, query) {
        const terms = Fuzzy.terms_of(query);
        const name = root.provider ? root.provider.name : "";
        const use_usage = !!root.provider && root.provider.rank_by_usage;
        const keep_order = !!root.provider && root.provider.keep_order;
        const cap = root.provider ? root.provider.max_results : 0;
        const usage = use_usage ? Pickers.frecencies(name) : ({});
        const out = [];
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            const f = usage[item.id] || 0;
            const bonus = f > 0 ? 12 * Math.log2(1 + f) : 0;
            if (terms.length === 0) {
                out.push({ item: item, positions: [], score: bonus, order: i });
                continue;
            }
            const m = Fuzzy.score_item(terms, item);
            if (m) out.push({ item: item, positions: m.positions, score: m.score + bonus, order: i });
        }
        if (cap > 0 && out.length > cap && !(keep_order && terms.length === 0)) {
            const cutoff = out.map(r => r.score).sort((a, b) => b - a)[cap - 1];
            return root.sort_ranked(out.filter(r => r.score >= cutoff), terms, keep_order).slice(0, cap);
        }
        if (!(keep_order && terms.length === 0)) root.sort_ranked(out, terms, keep_order);
        return cap > 0 ? out.slice(0, cap) : out;
    }

    function sort_ranked(out, terms, keep_order) {
        return out.sort((a, b) => b.score - a.score || (keep_order ? a.order - b.order : (terms.length > 0 ? a.item.label.length - b.item.label.length : 0) || a.item.label.localeCompare(b.item.label)));
    }

    function set_insert(on) {
        root.insert = on;
        if (on) {
            query_input.forceActiveFocus();
        } else {
            query_input.focus = false;
            body.forceActiveFocus();
        }
    }

    function activate() {
        const item = root.selected_item;
        if (!item || !root.provider) return;
        const p = root.provider;
        if (p.rank_by_usage) Pickers.record(p.name, item.id);
        ThemeAudio.play("confirm");
        if (!p.closes_picker) Pickers.close();
        p.activate(item);
    }

    // Like Tab completing a command in HyprVim's prompt: the list narrows to what lies under the item.
    function expand_selected() {
        const item = root.selected_item;
        if (!item || !root.provider) return;
        root.expand_item(item);
    }

    // Also a voice "expand N" (PickerProvider.expand_requested), so the search clears for it as it does for Tab.
    function expand_item(item) {
        const from = { query: query_input.text, id: item.id };
        if (!root.provider.expand(item)) return;
        root.expanded_from = root.expanded_from.concat([from]);
        query_input.text = "";
        root.selected = 0;
        root.scroll_to_start();
        ThemeAudio.play("confirm");
    }

    function go_back() {
        const from = root.expanded_from[root.expanded_from.length - 1] || { query: "", id: "" };
        root.expanded_from = root.expanded_from.slice(0, -1);
        root.provider.go_back();
        query_input.text = from.query;
        const row = root.results.findIndex(r => r.item.id === from.id);
        if (row >= 0) root.selected = row;
        ThemeAudio.play("cancel");
    }

    // j/k keep the column and wrap top to bottom; a short last row lands on its last item.
    function line_ends(to_end) {
        const n = root.results.length;
        if (n === 0) return;
        if (root.browse) {
            root.selected = BrowseLayout.line_end(root.browse_layout, root.selected, to_end);
            return;
        }
        const cols = root.columns;
        const start = cols === 1 ? 0 : root.selected - root.selected % cols;
        root.selected = to_end ? (cols === 1 ? n - 1 : Math.min(n - 1, start + cols - 1)) : start;
    }
    line_ends_enabled: true
    onLine_start: root.line_ends(false)
    onLine_end: root.line_ends(true)

    function move_row(delta) {
        const n = root.results.length;
        if (n === 0) return;
        const before = root.selected;
        const cols = root.columns;
        if (root.browse) {
            root.selected = BrowseLayout.line_moved(root.browse_layout, root.selected, delta);
        } else if (cols === 1) {
            root.selected = root.wrap_index(root.selected, delta, 0, n);
        } else {
            const rows = Math.ceil(n / cols);
            const col = root.selected % cols;
            const row = (Math.floor(root.selected / cols) + delta + rows) % rows;
            root.selected = Math.min(n - 1, row * cols + col);
        }
        if (root.selected !== before) ThemeAudio.play("cursor");
    }

    function set_preview_size(size) {
        if (size === root.preview_size) return;
        if (size !== "off") root.last_preview_size = size;
        root.preview_size = size;
        ThemeAudio.play("cursor");
        Qt.callLater(root.reveal_selected);
    }

    function swap_alt_preview() {
        if (!root.has_alt_preview) return;
        const next = BrowseLayout.alt_swapped(root.preview_size, root.last_preview_size, root.alt_preview_shown);
        root.alt_preview_shown = next.alt;
        if (next.size !== root.preview_size) root.set_preview_size(next.size);
        else ThemeAudio.play("cursor");
    }

    function set_browse_view(view) {
        root.browse_view = view;
        ThemeAudio.play("cursor");
        Qt.callLater(root.reveal_selected);
    }

    // A browse view keeps the selected card clear of the scroll cue's fades, which Contain alone would leave it under.
    function reveal_selected() {
        if (!root.browse) {
            grid.positionViewAtIndex(root.selected, GridView.Contain);
            return;
        }
        if (root.items_hidden || root.results.length === 0) return;
        const layout = root.browse_layout;
        const line = layout.lines[layout.item_line[root.selected]];
        if (!line) return;
        const fade = root.browse_split.overflows ? root.cue_fade : 0;
        browse_flick.contentY = Cue.reveal_target(line.y, line.height - root.browse_gap, browse_flick.contentY, browse_flick.height, layout.height, BrowseLayout.lead_of(layout, root.selected), fade);
    }

    function step(delta) {
        if (root.results.length === 0) return;
        const before = root.selected;
        root.selected = root.wrap_index(root.selected, delta, 0, root.results.length);
        if (root.selected !== before) ThemeAudio.play("cursor");
    }

    function handle_key(event) {
        const before = root.cursor_key();
        const ctrl = event.modifiers & Qt.ControlModifier;
        const k = event.key;
        if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            root.activate();
        } else if (k === Qt.Key_Down || (ctrl && (k === Qt.Key_J || k === Qt.Key_N))) {
            root.move_row(1);
        } else if (k === Qt.Key_Up || (ctrl && (k === Qt.Key_K || k === Qt.Key_P))) {
            root.move_row(-1);
        } else if (ctrl && (k === Qt.Key_Tab || k === Qt.Key_Backtab) && root.tabs.length > 0) {
            root.step_tab(k === Qt.Key_Tab ? 1 : -1);
            root.play_if_moved(before);
        } else if ((k === Qt.Key_Tab || k === Qt.Key_Backtab) && root.browse) {
            root.swap_alt_preview();
        } else if (k === Qt.Key_Tab && root.provider && root.provider.expands) {
            root.expand_selected();
        } else if (k === Qt.Key_Tab) {
            root.step(1);
        } else if (k === Qt.Key_Backtab) {
            root.step(-1);
        } else if (ctrl && k === Qt.Key_U) {
            query_input.text = "";
        } else if (root.insert || ctrl || (event.modifiers & Qt.AltModifier)) {
            return;
        } else if (k === Qt.Key_Backspace && root.provider && root.provider.can_go_back) {
            root.go_back();
        } else if (k === Qt.Key_Backspace && Popups.back_name !== "") {
            Popups.back();
        } else if (k === Qt.Key_J) {
            root.move_row(1);
        } else if (k === Qt.Key_K) {
            root.move_row(-1);
        } else if (k === Qt.Key_H || k === Qt.Key_Left) {
            root.step(-1);
        } else if (k === Qt.Key_L || k === Qt.Key_Right) {
            root.step(1);
        } else if (k === Qt.Key_I || event.text === "/") {
            root.set_insert(true);
        } else if (k === Qt.Key_A) {
            root.set_insert(true);
            query_input.cursorPosition = query_input.text.length;
        } else if (root.provider && root.provider.actions.some(a => a.key === event.text && (root.selected_item || a.needs_item === false))) {
            root.provider.run_action(event.text, root.selected_item);
            ThemeAudio.play("confirm");
        } else if (root.browse && (event.text === "=" || event.text === "+")) {
            root.set_preview_size(BrowseLayout.grown(root.preview_size));
        } else if (root.browse && event.text === "-") {
            root.set_preview_size(BrowseLayout.shrunk(root.preview_size));
        } else if (root.browse && event.text === "p") {
            root.set_preview_size(BrowseLayout.toggled(root.preview_size, root.last_preview_size));
        } else if (root.browse && event.text === "v") {
            root.set_browse_view(BrowseLayout.toggled_view(root.browse_view));
        } else if (root.browse && BrowseLayout.digit_index(event.text, root.shown_items) >= 0) {
            // Selects only: Enter opens, so a mistyped digit costs nothing.
            const before = root.selected;
            root.selected = BrowseLayout.digit_index(event.text, root.shown_items);
            if (root.selected !== before) ThemeAudio.play("cursor");
        } else {
            return;
        }
        event.accepted = true;
    }

    ListModel {
        id: slots
    }

    ListModel {
        id: line_slots
    }

    // A style's select art may take room at the left of a card (a cursor). Every card keeps it, so picking one does not
    // move or re-wrap its text; an unseen picked tile says how much.
    Loader {
        id: cursor_probe
        active: root.styled && root.browse
        visible: false

        sourceComponent: GridTile {
            kind: "entry"
            picked: true
            outline_only: root.st.selection_inverse
        }
    }
    readonly property real card_cursor_room: cursor_probe.item ? cursor_probe.item.cursor_room : 0

    FocusScope {
        id: body
        anchors.fill: parent
        anchors.margins: 12
        focus: true

        Keys.onPressed: event => root.handle_key(event)

        TabRows {
            id: tab_rows
            visible: root.tabs.length > 0
            width: parent.width
            height: visible ? implicitHeight : 0
            labels: root.tabs
            current: root.current_tab
            onPicked: index => root.set_tab(index)
        }

        Rectangle {
            id: query_bar
            y: root.tabs_space
            width: parent.width
            height: Style.px(30)
            radius: root.reticle_layout ? 0 : Style.radius(4)
            color: root.reticle_layout || root.styled ? "transparent" : Style.pal.bg_surface
            border.width: root.insert && !root.reticle_layout && !root.styled ? 1 : 0
            border.color: root.st.caret_color

            Loader {
                anchors.fill: parent
                active: root.styled

                sourceComponent: GridTile {
                    small: true
                    line_color: root.insert ? root.st.caret_color : base_line
                }
            }

            ReticleSearchBar {
                id: reticle_bar
                visible: root.reticle_layout
                anchors.fill: parent
                insert: root.insert
                mode_label: root.insert ? "INSERT" : "NORMAL"
                count: query_bar.width < Style.px(260) ? "" : root.results.length + "/" + (root.provider ? root.provider.items.length : 0)
            }

            Text {
                id: search_glyph
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{f002}"
                color: root.st.text_primary
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: root.st.fs(-2)
            }

            TextInput {
                id: query_input
                anchors.left: search_glyph.right
                anchors.leftMargin: 10
                anchors.right: status_label.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                focus: true
                clip: true
                color: root.st.text_fg
                selectionColor: root.st.selection_bg
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-1)
                onTextChanged: {
                    root.query = text;
                    if (root.is_open && root.provider) TypingSettings.remember("picker:" + root.provider.name, text);
                }
                // A static caret: the default one blinks for as long as the picker is open.
                cursorDelegate: Rectangle {
                    width: 2
                    visible: query_input.activeFocus
                    color: root.st.caret_color
                }

                Keys.onEscapePressed: root.set_insert(false)
                // Runs before TextInput's own handling, so Ctrl+K never falls through to delete-to-end-of-line.
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier;
                    const k = event.key;
                    if (k === Qt.Key_Backspace && query_input.text === "" && root.provider && root.provider.can_go_back) {
                        root.go_back();
                        event.accepted = true;
                        return;
                    }
                    if (k === Qt.Key_Backspace && query_input.text === "" && Popups.back_name !== "") {
                        Popups.back();
                        event.accepted = true;
                        return;
                    }
                    const nav = k === Qt.Key_Up || k === Qt.Key_Down || k === Qt.Key_Tab || k === Qt.Key_Backtab
                        || k === Qt.Key_Return || k === Qt.Key_Enter
                        || (ctrl && (k === Qt.Key_J || k === Qt.Key_K || k === Qt.Key_N || k === Qt.Key_P || k === Qt.Key_U));
                    if (nav) root.handle_key(event);
                }

                Text {
                    visible: query_input.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: query_input.width
                    elide: Text.ElideRight
                    text: root.provider ? root.provider.placeholder : ""
                    color: root.st.text_muted
                    font: query_input.font
                }
            }

            Text {
                id: status_label
                anchors.right: root.reticle_layout ? reticle_bar.right : mode_text.left
                anchors.rightMargin: (root.reticle_layout ? reticle_bar.readout_width : 0) + (text !== "" ? 10 : 0)
                anchors.verticalCenter: parent.verticalCenter
                text: root.provider ? root.provider.status_text : ""
                color: root.provider && root.provider.status_active ? root.st.text_accent : root.st.text_muted
                font: mode_text.font
            }

            Text {
                id: mode_text
                visible: !root.reticle_layout
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: (root.insert ? "INSERT" : "NORMAL") + (query_bar.width < Style.px(260) ? "" : "  " + root.results.length + "/" + (root.provider ? root.provider.items.length : 0))
                color: root.insert ? root.st.text_accent : root.st.text_primary
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-4)
                font.bold: true
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.set_insert(true)
            }
        }

        Item {
            id: list_area
            y: query_bar.y + query_bar.height + 8
            width: parent.width
            height: parent.height - y - (detail.visible ? detail.height + 6 : 0)

            // The docked and island lists.
            GridView {
                id: grid
                // Whole rows only. The half pixel keeps the anchored list, exactly N rows tall, from rounding down to N-1.
                // With no room for one row, keep the cut one rather than show nothing.
                height: Math.floor((parent.height + 0.5) / root.cell_height) * root.cell_height || parent.height
                snapMode: GridView.SnapToRow
                width: preview_loader.active ? parent.width * 0.62 : parent.width
                visible: !root.browse
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                cellWidth: Math.floor(width / root.columns)
                cellHeight: root.cell_height
                model: slots
                reuseItems: true
                delegate: row_delegate
            }

            // Browse: the cards sit under the preview, centered, in whole rows; the list's rows span the width, short
            // of the scroll cue's caret. A Flickable over lines laid out in BrowseLayout.lines_of rather than a
            // GridView: a GridView cannot put a header across a row, and when `v` changed its cell height while
            // scrolled it moved its originY off 0, so a contentY of 0 no longer showed the first row.
            Flickable {
                id: browse_flick
                x: root.browse_list ? 0 : Math.round((parent.width - root.columns * (root.card_width + root.card_gap) + root.card_gap) / 2)
                y: root.browse_split.preview_height > 0 ? root.browse_split.preview_height + root.card_gap : 0
                height: root.browse_split.view_height
                width: root.browse_list ? parent.width - root.cue_gutter : root.columns * (root.card_width + root.card_gap)
                contentWidth: width
                contentHeight: root.browse_layout.height
                visible: root.browse && !root.items_hidden
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Repeater {
                    model: line_slots
                    delegate: browse_line
                }
            }

            // Only a browse view: the docked and island lists keep their plain look.
            Loader {
                active: root.browse && !root.items_hidden
                sourceComponent: Component {
                    ScrollCue {
                        target: browse_flick
                        fade_height: root.cue_fade
                        gutter: root.cue_gutter
                    }
                }
            }

            // One line of the browse view: a group header, or a line of cards (one row in the list view).
            Component {
                id: browse_line

                Item {
                    id: line_slot
                    required property int index
                    readonly property var spec: root.browse_layout.lines[line_slot.index] || ({ kind: "items", title: "", first: 0, count: 0, y: 0, height: 0 })
                    // Only lines within a view's height of the view build their cards, so a long clipboard history
                    // stays cheap to show.
                    readonly property bool near: line_slot.y + line_slot.height > browse_flick.contentY - browse_flick.height && line_slot.y < browse_flick.contentY + 2 * browse_flick.height

                    y: line_slot.spec.y
                    width: browse_flick.width
                    height: line_slot.spec.height

                    ReticleGroupHeader {
                        visible: root.reticle_layout && line_slot.spec.kind === "header"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Style.px(6)
                        text: line_slot.spec.title
                    }

                    Item {
                        visible: !root.reticle_layout && line_slot.spec.kind === "header"
                        anchors.fill: parent

                        Text {
                            id: header_text
                            anchors.left: parent.left
                            anchors.leftMargin: Style.px(2)
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Style.px(8)
                            width: Math.min(implicitWidth, parent.width - Style.px(40))
                            elide: Text.ElideRight
                            text: line_slot.spec.title
                            textFormat: Text.PlainText
                            color: root.st.text_primary
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                            font.bold: true
                        }

                        Rectangle {
                            anchors.left: header_text.right
                            anchors.leftMargin: Style.px(10)
                            anchors.right: parent.right
                            anchors.verticalCenter: header_text.verticalCenter
                            height: 1
                            color: !root.styled ? Qt.alpha(Theme.ui_border, 0.6) : root.st.section_line.a > 0 ? root.st.section_line : root.st.section_fade.a > 0 ? root.st.section_fade : Qt.alpha(root.st.text_fg, 0.2)
                        }
                    }

                    Repeater {
                        model: line_slot.near && line_slot.spec.kind === "items" ? line_slot.spec.count : 0

                        // A card in the grid, or the whole line in the list view, with the provider's card or row (or the
                        // generic one) inside.
                        Item {
                            id: tile
                            required property int index
                            readonly property int entry_index: line_slot.spec.first + tile.index
                            readonly property var result: root.results[tile.entry_index] || ({ item: {}, positions: [] })
                            readonly property bool is_selected: tile.entry_index === root.selected
                            readonly property bool as_row: root.browse_list
                            // The room a styled frame takes: an inner ring round a card, a cursor at the left of a row.
                            readonly property real ring: (frame.item && frame.item.ring) || 0
                            readonly property real row_inset: (frame.item && frame.item.inset) || 0
                            // A styled card sits just inside its slot, so select art and glow that reach past it are not
                            // clipped at the edges of the view.
                            readonly property int bleed: root.styled && !tile.as_row ? 2 : 0
                            readonly property real card_pad: tile.bleed + Math.max(Style.px(8), tile.ring + Style.px(4))

                            x: tile.index * (root.card_width + root.card_gap)
                            width: tile.as_row ? browse_flick.width : root.card_width
                            height: tile.as_row ? root.list_row_height : root.card_height

                            HoverHandler {
                                id: card_hover
                            }

                            Loader {
                                id: frame
                                anchors.fill: parent
                                anchors.margins: tile.bleed
                                sourceComponent: root.reticle_layout ? reticle_frame : !root.styled ? boxed_frame : tile.as_row ? row_frame : card_frame
                            }

                            Component {
                                id: reticle_frame

                                Reticle.CardSlot {
                                    selected: tile.is_selected
                                }
                            }

                            Component {
                                id: boxed_frame

                                Rectangle {
                                    radius: Style.radius(tile.as_row ? 4 : 6)
                                    color: tile.is_selected ? Qt.tint(Theme.bg_crust, Qt.alpha(root.st.caret_color, 0.08)) : Theme.bg_crust
                                    border.width: tile.is_selected ? 2 : 1
                                    border.color: tile.is_selected ? root.st.caret_color : tile.as_row ? Qt.alpha(Theme.ui_border, 0.5) : Theme.ui_border
                                }
                            }

                            Component {
                                id: card_frame

                                GridTile {
                                    kind: "entry"
                                    picked: tile.is_selected
                                    pointer_over: card_hover.hovered
                                    outline_only: root.st.selection_inverse
                                }
                            }

                            // A picked row takes the card's outline instead of the menu row's own mark where the provider's
                            // row cannot take an inverse selection's ink, and where that mark is only a small hand.
                            Component {
                                id: row_frame

                                MenuRow {
                                    id: menu_row
                                    readonly property bool tile_marked: root.st.selection_inverse || root.st.hand_cursor
                                    selected: tile.is_selected && !menu_row.tile_marked

                                    Loader {
                                        anchors.fill: parent
                                        // The hand reaches 2px past its tile, and the view clips at a row's left edge.
                                        anchors.leftMargin: root.st.hand_cursor ? 2 : 0
                                        active: tile.is_selected && menu_row.tile_marked

                                        sourceComponent: GridTile {
                                            kind: "entry"
                                            picked: true
                                            outline_only: true
                                        }
                                    }
                                }
                            }

                            EntryBody {
                                anchors.fill: parent
                                anchors.leftMargin: !root.styled ? Style.px(root.reticle_layout ? 10 : 8) : tile.as_row ? Style.px(8) + tile.row_inset : tile.card_pad + root.card_cursor_room
                                anchors.rightMargin: tile.as_row ? Style.px(14) + tile_hint.width : root.styled ? tile.card_pad : Style.px(root.reticle_layout ? 10 : 8)
                                anchors.topMargin: tile.as_row ? Style.px(3) : root.styled ? tile.card_pad : Style.px(root.reticle_layout ? 9 : 8)
                                anchors.bottomMargin: anchors.topMargin
                                sourceComponent: tile.as_row ? (root.provider && root.provider.row ? root.provider.row : generic_row) : (root.provider && root.provider.card ? root.provider.card : generic_card)
                                result: tile.result
                                is_selected: tile.is_selected
                                // Only a GridTile frame has greys of its own.
                                tile: frame.item && frame.item.muted_ink !== undefined ? frame.item : null
                            }

                            // Placed by y, not anchors: `v` flips the view under a live tile, and anchors would have to
                            // swap between bottom and center.
                            QuickHint {
                                id: tile_hint
                                anchors.right: parent.right
                                anchors.rightMargin: Style.px(tile.as_row ? 8 : root.reticle_layout ? 8 : 3) + (tile.as_row ? 0 : tile.ring + tile.bleed)
                                y: tile.as_row ? Math.round((parent.height - height) / 2) : root.reticle_layout ? Style.px(8) : parent.height - height - Style.px(3) - tile.ring - tile.bleed
                                index: tile.entry_index
                                shown: root.shown_items
                                styled: root.styled
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    root.selected = tile.entry_index;
                                    root.activate();
                                }
                            }
                        }
                    }
                }
            }

            Component {
                id: generic_card

                GenericCard {
                    glyph_font: root.glyph_font
                }
            }

            Component {
                id: generic_row

                GenericRow {
                    glyph_font: root.glyph_font
                }
            }

            Component {
                id: row_delegate

                MenuRow {
                    id: row
                    required property int index
                    readonly property var result: root.results[row.index] || ({ item: {}, positions: [] })

                    width: grid.cellWidth - 4
                    height: grid.cellHeight - 2
                    base_radius: 6
                    selected: row.index === root.selected

                    EntryIcon {
                        id: row_icon
                        x: 8 + row.inset
                        anchors.verticalCenter: parent.verticalCenter
                        entry: row.result.item
                        glyph_font: root.glyph_font
                        glyph_color: row.fg(root.st.text_fg)
                    }

                    Text {
                        id: row_ordinal
                        readonly property real gap_to_label: Style.px(6)
                        visible: root.ordinal_chars > 0
                        anchors.left: row_icon.right
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: ordinal_metrics.width + row_ordinal.gap_to_label
                        text: row.result.item.ordinal || ""
                        textFormat: Text.PlainText
                        color: row.fg(root.st.text_muted)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-4)
                    }

                    TextMetrics {
                        id: ordinal_metrics
                        text: "0".repeat(root.ordinal_chars)
                        font: row_ordinal.font
                    }

                    Text {
                        id: row_label
                        anchors.left: row_ordinal.visible ? row_ordinal.right : row_icon.right
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, row.width - x - 8 - (row_desc.visible ? Style.px(40) : 0))
                        elide: Text.ElideRight
                        textFormat: Text.StyledText
                        text: Fuzzy.highlight(row.result.item.label || "", row.result.positions, String(row.fg(root.st.text_accent)))
                        color: row.fg(row.result.item.accent ? root.st.text_accent : root.st.text_fg)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-1)
                    }

                    Text {
                        id: row_desc
                        visible: root.columns === 1 && text !== "" && row.width - row_label.x - row_label.implicitWidth > Style.px(90)
                        anchors.left: row_label.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: row.result.item.description || ""
                        textFormat: Text.PlainText
                        color: row.fg(root.st.text_muted)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-4)
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.selected = row.index;
                            root.activate();
                        }
                    }
                }
            }

            Text {
                visible: root.results.length === 0 && !root.items_hidden
                anchors.centerIn: root.browse ? browse_flick : grid
                text: root.provider && root.provider.items.length > 0 ? "No matches" : root.provider ? root.provider.empty_text : "Nothing to pick"
                color: root.st.text_muted
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            // The browse preview's backdrop; a styled picker keeps it only behind a terminal preview, and the docked and
            // island previews sit on the popup itself. bg_core is kitty's background, which the agents' terminal preview also
            // blends its dim text toward.
            Rectangle {
                visible: root.browse && preview_loader.active && (!root.styled || (root.provider.terminal_preview && !root.showing_alt))
                anchors.fill: preview_loader
                radius: Style.radius(4)
                color: Theme.bg_core
            }

            Loader {
                id: preview_loader
                x: root.browse ? 0 : parent.width - width
                width: root.browse ? parent.width : parent.width * 0.38 - 8
                height: root.browse ? root.browse_split.preview_height : parent.height
                // Unloaded while the browse preview is off, so a live one (the agents' pane capture) stops polling.
                // Deliberately not gated on root.visible: unloading the preview in the same step that hides the window
                // held the hide for 100-300 ms, the layer still mapped (a close stutter, worst with Firefox tabs).
                // LazyPopup drops the preview with the rest of the picker once the layer is gone.
                active: !!root.provider && root.provider.preview !== null && !(root.browse && root.preview_size === "off")
                sourceComponent: root.showing_alt ? root.provider.alt_preview : root.provider ? root.provider.preview : null
            }

            Binding {
                target: preview_loader.item
                property: "entry"
                value: root.selected_item
                when: preview_loader.status === Loader.Ready && !root.showing_alt
            }
        }

        Text {
            id: detail
            // A browse card shows its own description.
            visible: !root.browse
            anchors.bottom: parent.bottom
            width: parent.width
            elide: Text.ElideRight
            text: root.selected_item && root.selected_item.description ? root.selected_item.description : " "
            textFormat: Text.PlainText
            color: root.st.text_muted
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-3)
        }
    }
}
