import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.ui.menu
import qs.theme
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import "PeakTray.js" as Pt

Popup {
    id: root

    popup_name: "tray"
    preferred_width: root.peak_layout ? 400 : 300
    title_value: root.peak_layout ? (root.items.length > 0 ? root.items.length + " APPS" : "EMPTY") : ""
    title_status: root.peak_layout || root.st.title_status
    footer_override: root.peak_layout ? (root.menu_inline ? "j/k move · Enter trigger · 1-9 pick · l submenu · h back · q close" : "h/j/k/l move · Enter activate · m menu · q close") : ""
    footer_hint: "j/k move · gg/G first/last · Enter open · m/l menu · q close"
    body_height: content.implicitHeight + 24
    jumps_enabled: true
    cursor_state: root.selected
    wheel_steps: true
    onWheel_stepped: (dir, horizontal) => {
        if (!horizontal) root.selected = root.clamp_index(root.selected, dir, 0, root.items.length);
    }

    readonly property var items: SystemTray.items.values

    property int selected: 0
    onItemsChanged: {
        if (selected >= items.length) selected = Math.max(0, items.length - 1);
        if (root.menu_inline && !(root.menu_item && root.menu_item.hasMenu)) root.menu_inline = false;
    }
    onSelectedChanged: root.menu_inline = false

    readonly property bool peak_layout: Style.popup_layout === "peak"
    readonly property var peak_cells: root.items.map(i => ({ icon: i.icon, name: root.app_name(i), status: root.detail(i) }))

    // Peak lists an app's menu under the grid in place of the native flyout, which stays for the other styles.
    // `menu_path` holds the submenu entries entered so far; the opener reads the innermost one.
    property bool menu_inline: false
    property var menu_path: []
    property int menu_selected: -1
    // The entry the cursor returns to when a submenu closes.
    property var menu_return: null
    readonly property var menu_item: root.items[root.selected] || null
    readonly property var menu_handle: !root.menu_inline ? null : root.menu_path.length > 0 ? root.menu_path[root.menu_path.length - 1] : root.menu_item ? root.menu_item.menu : null
    readonly property var menu_rows: !root.menu_inline || !menu_opener.children ? [] : menu_opener.children.values.map(e => ({
        entry: e,
        text: e.text,
        separator: e.isSeparator,
        enabled: e.enabled,
        check: e.buttonType === QsMenuButtonType.RadioButton ? "radio" : e.buttonType === QsMenuButtonType.CheckBox ? "box" : "",
        checked: e.checkState === Qt.Checked,
        submenu: e.hasChildren
    }))
    readonly property string menu_title: (root.menu_path.length > 0 ? root.menu_path[root.menu_path.length - 1].text : root.menu_item ? root.app_name(root.menu_item) : "") + " menu"

    // The entries load after the menu is set, so the cursor settles whenever the rows change.
    onMenu_rowsChanged: {
        if (!root.menu_inline) return;
        const back = root.menu_return ? root.menu_rows.findIndex(r => r.entry === root.menu_return) : -1;
        if (back >= 0) {
            root.menu_selected = back;
            root.menu_return = null;
        } else if (root.menu_selected < 0 || root.menu_selected >= root.menu_rows.length || !Pt.selectable(root.menu_rows[root.menu_selected])) {
            root.menu_selected = Pt.first_row(root.menu_rows);
        }
    }

    QsMenuOpener {
        id: menu_opener
        menu: root.menu_handle
    }

    readonly property bool is_open: Popups.open_name === "tray"
    onIs_openChanged: if (is_open) {
        root.selected = 0;
        root.menu_inline = false;
    }
    onMenu_inlineChanged: {
        root.menu_path = [];
        root.menu_selected = -1;
        root.menu_return = null;
    }
    search_enabled: true
    search_rows: root.items.map(i => root.app_name(i) + " " + root.detail(i))
    search_cursor: root.selected
    onSearch_select: index => root.selected = index
    onJump_first: root.selected = 0
    onJump_last: root.selected = Math.max(0, root.items.length - 1)

    function norm(str) {
        return (str || "").toLowerCase().replace(/[^a-z0-9]/g, "");
    }

    // Tray ids and window classes rarely match exactly (Betterbird_systray_icon vs eu.betterbird.Betterbird).
    function window_for(item_data) {
        const id = norm(item_data.id).replace(/systrayicon$|trayicon$|tray$/, "");
        const title = norm(item_data.title);
        for (const t of Hyprland.toplevels.values) {
            const cls = norm(t.lastIpcObject && t.lastIpcObject.class ? t.lastIpcObject.class : (t.wayland ? t.wayland.appId : ""));
            if (!cls) continue;
            if (cls === id || cls === title || (id.length >= 3 && (cls.includes(id) || id.includes(cls)))) return t;
        }
        return null;
    }

    // Some apps put status text in the title (Betterbird: "1 unread message\nInbox: 1").
    function app_name(item_data) {
        const title = item_data.title || "";
        if (title && title.indexOf("\n") < 0 && title.length <= 24) return title;
        const id = (item_data.id || "").replace(/[_-]?(systray|tray)[_-]?icon$/i, "");
        return id ? id.charAt(0).toUpperCase() + id.slice(1) : title.split("\n")[0];
    }

    function detail(item_data) {
        const line = (item_data.tooltipTitle || item_data.title || "").split("\n")[0];
        return line === root.app_name(item_data) ? "" : line;
    }

    function focus_window(t) {
        Hyprland.dispatch("hl.dsp.focus({ window = 'address:0x" + t.address + "' })");
    }

    function activate_row(item_data) {
        if (!item_data) return;
        ThemeAudio.play("confirm");
        if (item_data.onlyMenu) {
            root.open_menu(item_data, item_repeater.itemAt(root.items.indexOf(item_data)));
            return;
        }
        Popups.close();
        const win = root.window_for(item_data);
        if (win) {
            root.focus_window(win);
            return;
        }
        item_data.activate();
        refocus_timer.item_data = item_data;
        refocus_timer.restart();
    }

    // An app hidden to the tray has no window until activate() maps it.
    Timer {
        id: refocus_timer
        property var item_data: null
        interval: 400
        onTriggered: {
            Hyprland.refreshToplevels();
            const win = item_data ? root.window_for(item_data) : null;
            if (win) root.focus_window(win);
        }
    }

    QsMenuAnchor {
        id: menu_anchor
        anchor.edges: Edges.Bottom | Edges.Left
        anchor.gravity: Edges.Bottom | Edges.Right
        anchor.adjustment: PopupAdjustment.SlideX | PopupAdjustment.FlipX | PopupAdjustment.FlipY
        onClosed: root.suspend_grab = false
    }

    // Anchored to the row inside this popup so it opens next to it; the popup stays open underneath.
    function open_menu(item_data, source_item) {
        if (root.peak_layout) {
            root.open_menu_inline(root.items.indexOf(item_data));
            return;
        }
        if (!item_data || !item_data.hasMenu || !source_item) return;
        if (menu_anchor.visible) menu_anchor.close();
        root.suspend_grab = true;
        menu_anchor.menu = item_data.menu;
        menu_anchor.anchor.item = source_item;
        Qt.callLater(() => {
            if (!menu_anchor.visible) menu_anchor.open();
        });
    }

    function open_menu_inline(index) {
        const item_data = root.items[index];
        if (!item_data || !item_data.hasMenu) return;
        root.selected = index;
        root.menu_inline = true;
    }

    // Enter on a menu row: a submenu opens in place, anything else runs and closes the popup, as the flyout did.
    function menu_activate(index) {
        const row = root.menu_rows[index];
        if (!row || !Pt.selectable(row)) return;
        ThemeAudio.play("confirm");
        if (row.submenu) {
            root.menu_path = root.menu_path.concat([row.entry]);
            root.menu_selected = -1;
            return;
        }
        row.entry.triggered();
        Popups.close();
    }

    // h or Esc: one submenu out, then back to the grid.
    function menu_back() {
        ThemeAudio.play("cancel");
        if (root.menu_path.length > 0) {
            root.menu_return = root.menu_path[root.menu_path.length - 1];
            root.menu_path = root.menu_path.slice(0, -1);
        } else {
            root.menu_inline = false;
        }
    }

    // Peak's keys: the grid takes h/j/k/l and m, the open menu takes j/k, Enter, digits, l and h. Returns whether it took the key.
    function peak_key(event) {
        const plain = !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier));
        const key = event.key;
        const before = root.cursor_key();
        if (root.menu_inline) {
            const rows = root.menu_rows;
            if (key === Qt.Key_J || key === Qt.Key_Down) {
                root.menu_selected = Pt.step_row(rows, root.menu_selected, 1);
                ThemeAudio.play("cursor");
            } else if (key === Qt.Key_K || key === Qt.Key_Up) {
                root.menu_selected = Pt.step_row(rows, root.menu_selected, -1);
                ThemeAudio.play("cursor");
            } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
                root.menu_activate(root.menu_selected);
            } else if (key === Qt.Key_L || key === Qt.Key_Right) {
                if (rows[root.menu_selected] && rows[root.menu_selected].submenu) root.menu_activate(root.menu_selected);
            } else if (key === Qt.Key_H || key === Qt.Key_Left || key === Qt.Key_Escape) {
                root.menu_back();
            } else if (plain && key >= Qt.Key_1 && key <= Qt.Key_9) {
                root.menu_activate(Pt.pick_row(rows, key - Qt.Key_0));
            } else {
                return false;
            }
            return true;
        }
        if (root.items.length === 0) return false;
        const dx = key === Qt.Key_L ? 1 : key === Qt.Key_H ? -1 : 0;
        const dy = key === Qt.Key_J ? 1 : key === Qt.Key_K ? -1 : 0;
        if (plain && (dx !== 0 || dy !== 0)) {
            root.selected = root.grid_index(root.selected, dx, dy, root.items.length, Pt.columns, 0);
            root.play_if_moved(before);
            return true;
        }
        if (plain && key === Qt.Key_M) {
            root.open_menu_inline(root.selected);
            ThemeAudio.play("confirm");
            return true;
        }
        return false;
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: root.peak_layout ? peak_column.implicitHeight : main_column.implicitHeight
        focus: true

        Keys.onPressed: event => {
            if (root.peak_layout && root.peak_key(event)) {
                event.accepted = true;
                return;
            }
            const before = root.cursor_key();
            const item_data = root.items[root.selected];
            if (event.key === Qt.Key_J) {
                root.selected = root.wrap_index(root.selected, 1, 0, root.items.length);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_K) {
                root.selected = root.wrap_index(root.selected, -1, 0, root.items.length);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.activate_row(item_data);
                event.accepted = true;
            } else if (event.key === Qt.Key_M || event.key === Qt.Key_L) {
                root.open_menu(item_data, item_repeater.itemAt(root.selected));
                ThemeAudio.play("confirm");
                event.accepted = true;
            }
        }

        ColumnLayout {
            id: peak_column
            visible: root.peak_layout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: Math.round(Style.px(10))

            Text {
                Layout.fillWidth: true
                Layout.topMargin: Math.round(Style.px(14))
                Layout.bottomMargin: Math.round(Style.px(14))
                visible: root.items.length === 0
                horizontalAlignment: Text.AlignHCenter
                text: "No tray apps"
                color: Style.text_dim
                font.family: Style.font_family
                font.pixelSize: Style.fs(-1)
            }

            PeakTrayGrid {
                Layout.fillWidth: true
                visible: root.items.length > 0
                cells: root.peak_cells
                selected: root.selected
                cursor_shown: !root.menu_inline
                onActivated: index => {
                    root.selected = index;
                    root.activate_row(root.items[index]);
                }
                onMenu_requested: index => {
                    root.open_menu_inline(index);
                    ThemeAudio.play("confirm");
                }
                onSecondary: index => {
                    root.items[index].secondaryActivate();
                    ThemeAudio.play("confirm");
                    Popups.close();
                }
            }

            PeakTrayMenu {
                Layout.fillWidth: true
                visible: root.menu_inline
                title: root.menu_title
                rows: root.menu_rows
                selected: root.menu_selected
                onActivated: index => root.menu_activate(index)
            }
        }

        ColumnLayout {
            id: main_column
            visible: !root.peak_layout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 2

            Text {
                visible: root.items.length === 0
                text: "No tray apps"
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            Repeater {
                id: item_repeater
                model: root.items

                MenuRow {
                    id: item_row
                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    height: Style.px(26)
                    selected: item_row.index === root.selected

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6 + item_row.inset
                        anchors.rightMargin: 6 + item_row.key_space
                        spacing: 8

                        IconImage {
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            implicitSize: 16
                            source: item_row.modelData.icon
                        }

                        RowLabel {
                            label: root.app_name(item_row.modelData)
                            color: item_row.fg(root.st.text_fg)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }

                        RowLabel {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            wrapMode: Text.NoWrap
                            label: root.detail(item_row.modelData)
                            color: item_row.fg(root.st.text_dim)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => {
                            root.selected = item_row.index;
                            if (mouse.button === Qt.RightButton) {
                                root.open_menu(item_row.modelData, item_row);
                                ThemeAudio.play("confirm");
                            } else if (mouse.button === Qt.MiddleButton) {
                                item_row.modelData.secondaryActivate();
                                ThemeAudio.play("confirm");
                                Popups.close();
                            } else {
                                root.activate_row(item_row.modelData);
                            }
                        }
                    }
                }
            }
        }
    }
}
