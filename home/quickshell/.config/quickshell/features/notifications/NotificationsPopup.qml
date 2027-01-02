import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import qs.ui.menu
import qs.theme
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import "NotificationRows.js" as NotificationRows

Popup {
    id: root

    popup_name: "notifications"
    size_class: "large"
    preferred_width: root.reticle_layout ? 480 : 420
    fit_island: true
    // Modern asks for the width that keeps the header buttons beside the count, which otherwise drop to their own row on a
    // narrow island. Only Modern: wider fonts would grow the popup in styles that stack them.
    readonly property real inline_header_width: Math.ceil((header.info_width + header.columnSpacing + header.pair_width + 30) / Style.scale)
    min_width: root.reticle_layout ? 460 : Style.name === "modern" && root.inline_header_width <= root.preferred_width ? Math.max(360, root.inline_header_width) : 360
    title_value: root.reticle_layout ? root.counts_text : String(NotificationState.unread).padStart(2, "0") + "/" + String(NotificationState.history.length).padStart(2, "0")
    title_status: root.reticle_layout || root.st.title_status
    footer_hint: root.reticle_layout ? root.reticle_footer : ""
    footer_override: root.reticle_layout ? root.reticle_footer : ""
    body_height: content.implicitHeight + 24
    key_help: "Tab tabs · 1-3 select · [ ] order · j/k move · gg/G first/last · h/l action · H/L or 0/$ body/last · Enter open · d/x dismiss · C clear all · t dnd"

    readonly property int content_height: Style.px(460)
    readonly property bool reticle_layout: Style.popup_layout === "reticle"
    readonly property string reticle_footer: "j/k move · Enter open · d dismiss · q close"
    tabs: ["All", "Apps", "Critical"]
    // The sub-view is the tab's sort order; Popup keeps each tab's choice across tab switches.
    readonly property var app_sort_names: ["Latest activity", "By name"]
    readonly property var time_sort_names: ["Newest first", "Oldest first"]
    sub_views: root.current_tab === 1 ? root.app_sort_names : root.time_sort_names
    jumps_enabled: true
    cursor_state: [root.selected, root.action_index, root.reticle_cursor]
    wheel_steps: true
    onWheel_stepped: (dir, horizontal) => {
        if (root.reticle_layout) {
            if (!horizontal) root.reticle_move(dir);
            return;
        }
        if (horizontal || root.entry_rows.length === 0) return;
        root.selected = root.clamp_index(root.selected, dir, 0, root.entry_rows.length);
        root.scroll_to_selected();
    }

    property int selected: 0
    // -1 is the card body; 0.. are the selected card's action buttons.
    property int action_index: -1

    readonly property bool is_open: Popups.open_name === "notifications"
    onIs_openChanged: if (is_open) {
        root.selected = 0;
        root.action_index = -1;
        root.unread_ids = NotificationState.history.filter(e => !e.read).map(e => e.id);
        NotificationState.mark_read();
        if (root.reticle_layout) root.reticle_open();
    } else {
        // Leaving mid-clear still finishes the clear, so no stale close lands on a later open.
        clear_sequence.complete();
    }
    onCurrent_tabChanged: {
        root.selected = 0;
        root.reticle_cursor = 0;
    }
    onSelectedChanged: root.action_index = -1
    search_enabled: true
    search_rows: root.reticle_layout ? root.reticle_rows.map(r => r.type === "app" ? r.name : r.entry.notification ? r.entry.notification.summary + " " + r.entry.notification.appName : "") : root.entry_rows.map(r => r.entry.notification ? r.entry.notification.summary + " " + r.entry.notification.appName : "")
    search_cursor: root.reticle_layout ? root.reticle_cursor : root.selected
    onSearch_select: index => {
        if (root.reticle_layout) {
            root.reticle_cursor = index;
            root.reticle_scroll();
            return;
        }
        root.selected = index;
        root.scroll_to_selected();
    }
    onJump_first: root.go_first()
    onJump_last: root.go_last()
    line_ends_enabled: true
    onLine_start: root.move_action(-99)
    onLine_end: root.move_action(99)

    function day_label(ms) {
        const d = new Date(ms);
        const now = new Date();
        const d0 = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
        const t0 = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        const diff_days = Math.round((t0 - d0) / 86400000);
        if (diff_days === 0) return "Today";
        if (diff_days === 1) return "Yesterday";
        return Qt.formatDate(d, "dddd, MMM d");
    }

    // --- Rows: a flat, typed list the ListView renders directly (day/app headers mixed with entries) ---

    function build_all_rows() {
        const entries = root.current_sub === 0 ? NotificationState.history.slice() : NotificationState.history.slice().reverse();
        const rows = [];
        let last_label = null;
        for (const e of entries) {
            const label = root.day_label(e.time);
            if (label !== last_label) {
                rows.push({ type: "day", label: label });
                last_label = label;
            }
            rows.push({ type: "entry", entry: e });
        }
        return rows;
    }

    function build_apps_rows() {
        const groups = Object.create(null);
        for (const e of NotificationState.history) {
            const name = e.notification ? e.notification.appName : "Unknown";
            const icon = e.notification ? e.notification.appIcon : "";
            if (!groups[name]) groups[name] = { name: name, icon: icon, entries: [] };
            groups[name].entries.push(e);
        }
        const group_list = Object.values(groups);
        for (const g of group_list) g.entries.sort((a, b) => b.time - a.time);
        if (root.current_sub === 0) group_list.sort((a, b) => (b.entries[0] ? b.entries[0].time : 0) - (a.entries[0] ? a.entries[0].time : 0));
        else group_list.sort((a, b) => a.name.localeCompare(b.name));

        const rows = [];
        for (const g of group_list) {
            rows.push({ type: "app_header", name: g.name, icon: g.icon, count: g.entries.length });
            for (const e of g.entries) rows.push({ type: "entry", entry: e });
        }
        return rows;
    }

    function build_critical_rows() {
        const critical = NotificationState.history.filter(e => e.notification && e.notification.urgency === NotificationUrgency.Critical);
        const entries = root.current_sub === 0 ? critical : critical.reverse();
        return entries.map(e => ({ type: "entry", entry: e }));
    }

    readonly property var rows: root.current_tab === 0 ? root.build_all_rows() : root.current_tab === 1 ? root.build_apps_rows() : root.build_critical_rows()
    readonly property var entry_rows: root.rows.filter(r => r.type === "entry")

    onEntry_rowsChanged: root.selected = Math.max(0, Math.min(root.selected, root.entry_rows.length - 1))

    function scroll_to_selected() {
        const sel = root.entry_rows[root.selected];
        if (!sel) return;
        const idx = root.rows.findIndex(r => r.type === "entry" && r.entry === sel.entry);
        if (idx >= 0) row_list.positionViewAtIndex(idx, ListView.Contain);
    }

    function move_selected(delta) {
        if (root.entry_rows.length === 0) return;
        root.selected = root.wrap_index(root.selected, delta, 0, root.entry_rows.length);
        root.scroll_to_selected();
    }

    function go_first() {
        if (root.reticle_layout) {
            root.reticle_cursor = 0;
            root.reticle_scroll();
            return;
        }
        root.selected = 0;
        root.scroll_to_selected();
    }

    function go_last() {
        if (root.reticle_layout) {
            root.reticle_cursor = Math.max(0, root.reticle_rows.length - 1);
            root.reticle_scroll();
            return;
        }
        root.selected = Math.max(0, root.entry_rows.length - 1);
        root.scroll_to_selected();
    }

    function select_entry(entry) {
        const idx = root.entry_rows.findIndex(r => r.entry.id === entry.id);
        if (idx >= 0) root.selected = idx;
    }

    function dismiss_selected() {
        if (clear_sequence.running) return;
        ThemeAudio.play("confirm");
        const sel = root.entry_rows[root.selected];
        if (sel) NotificationState.dismiss(sel.entry);
    }

    // Fade the list, dismiss what was there when clear was asked for, then close after a beat.
    readonly property int clear_fade_ms: 180
    readonly property int clear_close_delay_ms: 150

    // Notifications arriving during the fade are not in this snapshot, so they survive. So does a replacement of a
    // snapshotted id: dismiss resolves by id, so it is skipped when the live entry is no longer the snapshotted object.
    property var clear_targets: []

    function clear_and_close() {
        if (clear_sequence.running) return;
        ThemeAudio.play("confirm");
        const targets = NotificationState.clearable_entries();
        if (targets.length === 0) {
            Popups.close();
            return;
        }
        root.clear_targets = targets;
        clear_sequence.start();
    }

    function actions_of(entry) {
        const all = entry && entry.notification && entry.notification.actions ? entry.notification.actions : [];
        const list = [];
        for (let i = 0; i < all.length; i++) if (all[i].identifier !== "default") list.push(all[i]);
        return list;
    }

    function move_action(delta) {
        const sel = root.reticle_layout ? root.reticle_row : root.entry_rows[root.selected];
        const count = sel ? root.actions_of(sel.entry).length : 0;
        root.action_index = Math.max(-1, Math.min(count - 1, root.action_index + delta));
    }

    function invoke_selected() {
        const sel = root.entry_rows[root.selected];
        if (sel) root.invoke_entry(sel.entry);
    }

    // The focused action button, else the notification's default action; a default closes the popup.
    function invoke_entry(entry) {
        if (clear_sequence.running) return;
        ThemeAudio.play("confirm");
        const actions = root.actions_of(entry);
        if (root.action_index >= 0 && root.action_index < actions.length) {
            NotificationState.invoke_action(entry, actions[root.action_index]);
            root.action_index = -1;
            NotificationState.close_popup_if_empty();
        } else {
            NotificationState.invoke_default(entry);
            Popups.close();
        }
    }

    // --- Reticle layout: the Apps tab is one row per app (NotificationRows.visible_rows), the chosen app open in place ---

    // The ids of what was unread when the popup opened, which mark_read then clears; the counts and markers use them.
    property var unread_ids: []
    property string reticle_expanded: ""
    property int reticle_cursor: 0
    readonly property bool clearing: clear_sequence.running
    readonly property int unread_count: NotificationRows.unread_count(NotificationState.history, root.unread_ids)
    readonly property string counts_text: root.unread_count + " UNREAD / " + NotificationState.history.length + " TOTAL"
    readonly property var reticle_rows: root.reticle_layout ? NotificationRows.visible_rows(root.rows, root.current_tab === 1, root.reticle_expanded, root.is_critical, root.is_unread) : []
    readonly property var reticle_row: root.reticle_rows[root.reticle_cursor] || null
    onReticle_rowsChanged: root.reticle_cursor = NotificationRows.step(root.reticle_rows.length, root.reticle_cursor, 0)
    onReticle_cursorChanged: root.action_index = -1

    function is_critical(entry) {
        return !!entry.notification && entry.notification.urgency === NotificationUrgency.Critical;
    }

    function is_unread(entry) {
        return !entry.read || root.unread_ids.indexOf(entry.id) >= 0;
    }

    // Opens on the Apps tab with the app of the latest activity expanded, as board variant C shows it.
    function reticle_open() {
        root.set_tab(1);
        // The newest app by history, whatever the sort: By name lists it elsewhere than first.
        root.reticle_expanded = NotificationRows.latest_app(NotificationState.history);
        root.reticle_cursor = Math.max(0, root.reticle_rows.findIndex(r => r.type === "app" && r.name === root.reticle_expanded));
        root.reticle_scroll();
    }

    function reticle_scroll() {
        if (reticle_body.item) reticle_body.item.scroll_to_cursor();
    }

    function reticle_move(delta) {
        root.reticle_cursor = NotificationRows.step(root.reticle_rows.length, root.reticle_cursor, delta);
        root.reticle_scroll();
    }

    // One app is open at a time. Opening one folds another above it, so the cursor follows the app by name.
    function reticle_toggle(name, open) {
        root.reticle_expanded = open ? name : "";
        const at = root.reticle_rows.findIndex(r => r.type === "app" && r.name === name);
        if (at >= 0) root.reticle_cursor = at;
        root.reticle_scroll();
    }

    function reticle_click(index) {
        const again = index === root.reticle_cursor;
        root.reticle_cursor = index;
        const row = root.reticle_rows[index];
        // A second click on a selected note opens it, unless its action buttons are showing: those keep the selection.
        if (row && row.type === "entry" && again && root.actions_of(row.entry).length === 0) root.invoke_entry(row.entry);
        else if (row && row.type === "app") root.reticle_toggle(row.name, !row.expanded);
    }

    function reticle_invoke_action(entry, action) {
        if (!action) return;
        ThemeAudio.play("confirm");
        NotificationState.invoke_action(entry, action);
        NotificationState.close_popup_if_empty();
    }

    function reticle_dismiss() {
        if (clear_sequence.running || !root.reticle_row) return;
        ThemeAudio.play("confirm");
        const targets = root.reticle_row.type === "app" ? NotificationRows.group_entries(root.rows, root.reticle_row.name) : [root.reticle_row.entry];
        for (const entry of targets) NotificationState.dismiss(entry);
    }

    // True when the key was a Reticle center key; the rest (t, Shift+C, Shift+D) go to the shared handler.
    function reticle_key(event) {
        const shift = event.modifiers & Qt.ShiftModifier;
        const row = root.reticle_row;
        const before = root.cursor_key();
        if (event.key === Qt.Key_J || event.key === Qt.Key_K) {
            root.reticle_move(event.key === Qt.Key_J ? 1 : -1);
        } else if (event.key === Qt.Key_L && !shift) {
            if (!row) return true;
            if (row.type === "entry") root.move_action(1);
            else if (!row.expanded) root.reticle_toggle(row.name, true);
            else root.reticle_move(1);
        } else if (event.key === Qt.Key_H && !shift) {
            if (!row) return true;
            if (row.type === "entry" && root.action_index >= 0) {
                root.move_action(-1);
            } else if (root.current_tab === 1) {
                const app = NotificationRows.owning_app(root.reticle_rows, root.reticle_cursor);
                if (app >= 0 && (row.type === "entry" || row.expanded)) {
                    root.reticle_cursor = app;
                    root.reticle_toggle(root.reticle_rows[app].name, false);
                    root.reticle_scroll();
                }
            }
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!row) return true;
            if (row.type === "app") root.reticle_toggle(row.name, !row.expanded);
            else root.invoke_entry(row.entry);
        } else if ((event.key === Qt.Key_D && !shift) || event.key === Qt.Key_X) {
            root.reticle_dismiss();
        } else {
            return false;
        }
        root.play_if_moved(before);
        return true;
    }

    function handle_key(event) {
        if (root.reticle_layout && root.reticle_key(event)) {
            event.accepted = true;
            return;
        }
        const before = root.cursor_key();
        if (event.key === Qt.Key_J) {
            root.move_selected(1);
            root.play_if_moved(before);
            event.accepted = true;
        } else if (event.key === Qt.Key_K) {
            root.move_selected(-1);
            root.play_if_moved(before);
            event.accepted = true;
        } else if (event.key === Qt.Key_L) {
            root.move_action(event.modifiers & Qt.ShiftModifier ? 99 : 1);
            root.play_if_moved(before);
            event.accepted = true;
        } else if (event.key === Qt.Key_H) {
            root.move_action(event.modifiers & Qt.ShiftModifier ? -99 : -1);
            root.play_if_moved(before);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.invoke_selected();
            event.accepted = true;
        } else if (event.key === Qt.Key_T || (event.key === Qt.Key_D && (event.modifiers & Qt.ShiftModifier))) {
            NotificationState.toggle_dnd();
            ThemeAudio.play("confirm");
            event.accepted = true;
        } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ShiftModifier)) {
            root.clear_and_close();
            event.accepted = true;
        } else if (event.key === Qt.Key_D || event.key === Qt.Key_X) {
            root.dismiss_selected();
            event.accepted = true;
        }
    }

    // The list the clear fades: Reticle's own, else the default one.
    readonly property Item fade_list: root.reticle_layout && reticle_body.item ? reticle_body.item.list : row_list

    SequentialAnimation {
        id: clear_sequence
        NumberAnimation {
            target: root.fade_list
            property: "opacity"
            to: 0
            duration: root.clear_fade_ms
            easing.type: Easing.InQuad
        }
        ScriptAction {
            script: {
                for (const entry of root.clear_targets) if (NotificationState.resolve(entry) === entry) NotificationState.dismiss(entry);
                root.clear_targets = [];
                root.fade_list.opacity = 1;
            }
        }
        PauseAnimation { duration: root.clear_close_delay_ms }
        ScriptAction { script: if (root.is_open) Popups.close() }
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        implicitHeight: root.reticle_layout ? reticle_body.implicitHeight : main_column.implicitHeight
        clip: true
        focus: true

        Keys.onPressed: event => root.handle_key(event)

        Loader {
            id: reticle_body
            active: root.reticle_layout
            visible: active
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            sourceComponent: NotificationsReticle {
                popup: root
            }
        }

        ColumnLayout {
            id: main_column
            visible: !root.reticle_layout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 8

            // --- Header: buttons beside the title when it still fits, else on their own row (stacked if even a pair won't fit) ---
            GridLayout {
                id: header
                readonly property real info_width: (bell.visible ? bell.implicitWidth + 14 : 0) + Math.max(title_text.visible ? title_text.implicitWidth : 0, count_text.implicitWidth)
                readonly property real pair_width: dnd_button.implicitWidth + header.columnSpacing + clear_button.implicitWidth
                readonly property bool buttons_inline: header.width >= header.info_width + header.columnSpacing + header.pair_width
                readonly property bool buttons_pair: header.width >= header.pair_width

                Layout.fillWidth: true
                columns: header.buttons_inline ? 3 : header.buttons_pair ? 2 : 1
                columnSpacing: 8
                rowSpacing: 6

                RowLayout {
                    Layout.columnSpan: header.buttons_inline ? 1 : header.columns
                    Layout.fillWidth: true
                    spacing: 14

                    // The style's title tab already names the popup.
                    Text {
                        id: bell
                        visible: !Style.show_title
                        text: NotificationState.dnd ? "\u{f009b}" : "\u{f009a}"
                        color: NotificationState.dnd ? Style.text_dim : Style.pal.primary
                        font.family: Style.font_family
                        font.pixelSize: 40
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0

                        Text {
                            id: title_text
                            visible: !Style.show_title
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: "Notifications"
                            color: Style.pal.fg
                            font.bold: true
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(6)
                        }

                        Text {
                            id: count_text
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: NotificationState.unread + " unread · " + NotificationState.history.length + " total"
                            color: Style.text_muted
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-2)
                        }
                    }
                }

                HeaderButton {
                    id: dnd_button
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: !header.buttons_inline
                    icon: "\u{f009b}"
                    label: "DND"
                    key_hint: Style.row_keys ? "t" : "D"
                    active: NotificationState.dnd
                    onActivated: {
                        NotificationState.toggle_dnd();
                        ThemeAudio.play("confirm");
                    }
                }

                HeaderButton {
                    id: clear_button
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: !header.buttons_inline
                    icon: "\u{f0a7a}"
                    label: "Clear all"
                    key_hint: "C"
                    onActivated: root.clear_and_close()
                }
            }

            TabRows {
                Layout.fillWidth: true
                labels: root.tabs
                current: root.current_tab
                font_size: Style.fs(-1)
                tab_height: Style.px(28)
                onPicked: i => {
                    root.set_tab(i);
                    ThemeAudio.play("cursor");
                }
            }

            // --- Content: fixed height so the panel never resizes as entries change ---
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.content_height

                ColumnLayout {
                    anchors.centerIn: parent
                    visible: root.rows.length === 0
                    spacing: 6

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: NotificationState.dnd ? "\u{f009b}" : "\u{f009a}"
                        color: Style.text_dim
                        font.family: Style.font_family
                        font.pixelSize: 48
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.current_tab === 2 ? "Nothing critical" : "All caught up"
                        color: Style.text_dim
                        font.family: Style.font_family
                        font.pixelSize: Style.font_size
                    }
                }

                ListView {
                    id: row_list
                    anchors.fill: parent
                    enabled: !clear_sequence.running
                    visible: root.rows.length > 0
                    clip: true
                    spacing: 6
                    // An index model reads the live rows; an array model would snapshot copies of them.
                    model: root.rows.length

                    delegate: Item {
                        id: row_item
                        required property int index
                        readonly property var modelData: root.rows[row_item.index] || ({ type: "" })

                        width: ListView.view.width
                        height: row_item.modelData.type === "day" ? day_text.implicitHeight + 6 : row_item.modelData.type === "app_header" ? app_header.implicitHeight + 4 : card.implicitHeight
                        clip: true

                        Text {
                            id: day_text
                            visible: row_item.modelData.type === "day"
                            width: parent.width
                            elide: Text.ElideRight
                            text: row_item.modelData.type !== "day" ? "" : Style.section_rule ? "── " + row_item.modelData.label + " " + "─".repeat(160) : row_item.modelData.label
                            color: Style.text_dim
                            font.bold: true
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-2)
                        }

                        RowLayout {
                            id: app_header
                            visible: row_item.modelData.type === "app_header"
                            width: parent.width
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                visible: row_item.modelData.type === "app_header" && row_item.modelData.icon !== ""
                                source: row_item.modelData.type === "app_header" ? Quickshell.iconPath(row_item.modelData.icon, true) : ""
                                sourceSize.width: width * 2
                                sourceSize.height: height * 2
                                fillMode: Image.PreserveAspectFit
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                                text: row_item.modelData.type === "app_header" ? row_item.modelData.name + "  ·  " + row_item.modelData.count : ""
                                color: Style.text_muted
                                font.bold: true
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-1)
                            }
                        }

                        NotificationCard {
                            id: card
                            visible: row_item.modelData.type === "entry"
                            width: row_item.width
                            entry: row_item.modelData.type === "entry" ? row_item.modelData.entry : null
                            unread: row_item.modelData.type === "entry" && !row_item.modelData.entry.read
                            selected: !!(row_item.modelData.type === "entry" && root.entry_rows[root.selected] && root.entry_rows[root.selected].entry.id === row_item.modelData.entry.id)
                            focused_action: card.selected ? root.action_index : -1
                            onSelect_requested: root.select_entry(row_item.modelData.entry)
                            onInvoke_requested: {
                                ThemeAudio.play("confirm");
                                NotificationState.invoke_default(row_item.modelData.entry);
                                Popups.close();
                            }
                        }
                    }
                }
            }

            // --- Sub-view pills: per-tab sort order, under the content; a click flips the order ---
            TabRows {
                Layout.fillWidth: true
                chips: true
                labels: root.sub_views
                current: root.current_sub
                reserve_labels: [root.app_sort_names, root.time_sort_names]
                onPicked: {
                    root.step_sub(1);
                    ThemeAudio.play("cursor");
                }
            }

            MenuFooter {
                Layout.fillWidth: true
                wrap: true
                text: root.help_hint
            }
        }
    }
}
