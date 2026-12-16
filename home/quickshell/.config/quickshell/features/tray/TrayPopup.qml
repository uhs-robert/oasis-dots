import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.ui.menu
import qs.theme
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import "ReticleTray.js" as Pt
import "../../ui/scroll/ScrollCue.js" as Cue
import qs.ui.scroll

Popup {
    id: root

    popup_name: "tray"
    preferred_width: root.grid_layout ? 400 : 300
    title_value: root.reticle_layout ? (root.items.length > 0 ? root.items.length + " APPS" : "EMPTY") : root.grid_layout ? Style.grid_cased(root.items.length > 0 ? root.items.length + (root.items.length === 1 ? " app" : " apps") : "Empty") : ""
    title_status: root.reticle_layout || root.grid_layout || root.st.title_status
    footer_override: root.menu_shown ? "j/k move · Enter trigger · 1-9 pick · h back · q close" : root.grid_layout ? "h/j/k/l move · Enter activate · m menu · q close" : ""
    footer_hint: "j/k move · gg/G first/last · Enter open · m/l menu · q close"
    body_height: content.implicitHeight + 24
    // The surface stays at the cap while the drawn panel grows to its content, so opening a menu never resizes the layer.
    reserve_height: root.content_cap + 24
    jumps_enabled: true
    cursor_state: root.selected
    wheel_steps: true
    onWheel_stepped: (dir, horizontal) => {
        if (horizontal) return;
        if (root.menu_inline) root.menu_selected = Pt.step_row(root.menu_rows, root.menu_selected, dir);
        else root.selected = root.clamp_index(root.selected, dir, 0, root.items.length);
    }

    readonly property var items: SystemTray.items.values

    property int selected: 0
    // An open inline menu stays on the app it was opened for. When the list changes, the cursor follows that app to its
    // new index, and the menu closes if the app left or lost its menu.
    onItemsChanged: {
        const at = root.items.indexOf(root.menu_item);
        if (root.menu_inline) {
            if (at < 0 || !root.menu_item.hasMenu) root.menu_inline = false;
            else root.selected = at;
        }
        if (selected >= items.length) selected = Math.max(0, items.length - 1);
    }
    onSelectedChanged: {
        if (root.items[root.selected] !== root.menu_item) root.menu_inline = false;
        root.reveal_later();
    }

    // The Reticle title, footers and the inline menu's look follow the popup layout; the icon grid, its keys and its width
    // follow the tray layout (Style.tray_grid), which a style can set to a grid without the rest of Reticle.
    readonly property bool reticle_layout: Style.popup_layout === "reticle"
    readonly property bool grid_layout: Style.tray_grid

    // Both layouts list an app's menu under the grid or app list in place of the native flyout, which stays for
    // submenus: Quickshell replaces a submenu's entry objects while it is open, which left an inline submenu list
    // holding a destroyed entry, so a row that opens a submenu hands over to the native flyout. TrayMenu holds both.
    property bool menu_inline: false
    // The menu is drawn once its entries have loaded, so the body height changes once and not first by the empty title.
    readonly property bool menu_shown: root.menu_inline && root.menu_rows.length > 0
    property int menu_selected: -1
    property var menu_item: null
    readonly property var menu_rows: root.menu_inline ? TrayMenu.rows : []
    readonly property string menu_title: (root.menu_item ? root.app_name(root.menu_item) : "") + " menu"

    // The entries load after the menu is set, so the cursor settles whenever the rows change.
    onMenu_rowsChanged: {
        if (!root.menu_inline) return;
        if (root.menu_selected < 0 || root.menu_selected >= root.menu_rows.length || !Pt.selectable(root.menu_rows[root.menu_selected])) root.menu_selected = Pt.first_row(root.menu_rows);
        root.reveal_later();
    }

    // The delegate under the cursor: the open menu's row, a grid cell, or an app row in the classic list.
    function selected_row() {
        // A menu with nothing selectable has no selected row; its first row keeps the menu in view.
        if (root.menu_shown) return menu_view.row_item(Math.max(0, root.menu_selected));
        if (!root.grid_layout) return item_repeater.itemAt(root.selected);
        return reticle_grid.cell_item(root.selected);
    }

    // Where the selected row sits in the scrolled column (see selected_row), kept
    // clear of the scroll cue's fades. A short list never scrolls: the target clamps to 0.
    function reveal_selected() {
        const row = root.selected_row();
        if (!row || scroller.height >= scroller.contentHeight) return;
        const top = row.mapToItem(scroller.contentItem, 0, 0).y;
        scroller.contentY = Cue.reveal_target(top, row.height, scroller.contentY, scroller.height, scroller.contentHeight, 0, scroll_cue.fade_height);
    }
    function reveal_later() {
        if (root.is_open) Qt.callLater(root.reveal_selected);
    }
    onMenu_selectedChanged: root.reveal_later()

    onMenu_itemChanged: TrayMenu.show(root.menu_inline ? root.menu_item : null)
    Component.onDestruction: {
        // The flyout first: a submenu flyout holds only its entry, which goes with the menu that show(null) lets go.
        TrayMenu.close_flyout();
        TrayMenu.show(null);
    }

    Connections {
        target: TrayMenu
        function onFlyout_closed() {
            root.suspend_grab = false;
        }
    }

    readonly property bool is_open: Popups.open_name === "tray"
    onIs_openChanged: if (is_open) {
        scroller.contentY = 0;
        root.selected = 0;
        root.menu_inline = false;
    }
    onMenu_inlineChanged: {
        scroller.contentY = 0;
        root.reveal_later();
        root.menu_selected = -1;
        TrayMenu.show(root.menu_inline ? root.menu_item : null);
    }
    search_enabled: true
    search_rows: root.items.map(i => root.app_name(i) + " " + root.detail(i))
    search_cursor: root.selected
    onSearch_select: index => root.selected = index
    onJump_first: root.selected = 0
    onJump_last: root.selected = Math.max(0, root.items.length - 1)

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

    function activate_row(item_data) {
        if (!item_data) return;
        ThemeAudio.play("confirm");
        if (item_data.onlyMenu) {
            root.open_menu(item_data);
            return;
        }
        // The popup is destroyed once it has closed, so the focus work runs from the singleton.
        TrayMenu.activate_after_close(item_data);
    }

    // Anchored to the row inside this popup so it opens next to it; the popup stays open underneath.
    function open_menu(item_data) {
        root.open_menu_inline(root.items.indexOf(item_data));
    }

    function open_native_menu(item_data, source_item, menu_handle) {
        if (!item_data || !item_data.hasMenu || !source_item) return;
        // After open_flyout, which closes an open flyout first and so clears the flag.
        TrayMenu.open_flyout(menu_handle || item_data.menu, source_item);
        root.suspend_grab = true;
    }

    function open_menu_inline(index) {
        const item_data = root.items[index];
        if (!item_data || !item_data.hasMenu) return;
        root.menu_item = item_data;
        root.selected = index;
        root.menu_inline = true;
    }

    // Enter on a menu row: a submenu opens in the native flyout, anything else runs and closes the popup, as the flyout did.
    function menu_activate(index) {
        const row = root.menu_rows[index];
        if (!row || !Pt.selectable(row)) return;
        ThemeAudio.play("confirm");
        if (row.submenu) {
            root.open_native_menu(root.menu_item, menu_view.row_item(index) || menu_view, row.entry);
            return;
        }
        TrayMenu.trigger_after_close(row, index);
    }

    // h or Esc: back to the grid.
    function menu_back() {
        ThemeAudio.play("cancel");
        root.menu_inline = false;
    }

    // The open menu's keys: j/k, Enter, digits, l and h. Returns whether it took the key.
    function menu_key(event) {
        const plain = !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier));
        const key = event.key;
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
            // Revealed before the activation, which anchors a submenu flyout to the row.
            const index = Pt.pick_row(rows, key - Qt.Key_0);
            if (index >= 0) {
                root.menu_selected = index;
                root.reveal_selected();
            }
            root.menu_activate(index);
        } else {
            return false;
        }
        return true;
    }

    // Reticle's grid keys: h/j/k/l and m. Returns whether it took the key.
    function reticle_key(event) {
        const plain = !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier));
        const key = event.key;
        const before = root.cursor_key();
        if (root.items.length === 0) return false;
        const dx = key === Qt.Key_L ? 1 : key === Qt.Key_H ? -1 : 0;
        const dy = key === Qt.Key_J ? 1 : key === Qt.Key_K ? -1 : 0;
        if (plain && (dx !== 0 || dy !== 0)) {
            root.selected = root.grid_index(root.selected, dx, dy, root.items.length, reticle_grid.columns, 0);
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

    readonly property real content_cap: Math.max(Style.px(120), (root.screen ? root.screen.height : 1080) * 0.6 - root.header_height - root.footer_height - root.drop_room - 24)

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        // The whole popup stays within 60% of the screen height, so a long menu scrolls instead of running past the
        // screen edge. The floor keeps a few rows visible on a very small screen.
        implicitHeight: Math.min(scroller.contentHeight, root.content_cap)
        focus: true

        Keys.onPressed: event => {
            if (root.menu_inline ? root.menu_key(event) : root.grid_layout && root.reticle_key(event)) {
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
                root.open_menu(item_data);
                ThemeAudio.play("confirm");
                event.accepted = true;
            }
        }

        Flickable {
            id: scroller
            anchors.fill: parent
            contentWidth: width
            contentHeight: stack.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // Keys and the wheel step the popup's cursor; the Flickable only follows it.
            interactive: false
            onContentHeightChanged: root.reveal_later()

            ColumnLayout {
                id: stack
                width: scroller.width
                spacing: Math.round(Style.px(10))

                ColumnLayout {
                    id: reticle_column
                    visible: root.grid_layout
                    Layout.fillWidth: true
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

                    ReticleTrayGrid {
                        id: reticle_grid
                        Layout.fillWidth: true
                        visible: root.items.length > 0
                        popup: root
                        full_width: scroller.width
                        cells: root.items
                        selected: root.selected
                        cursor_shown: !root.menu_shown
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
                }

                ColumnLayout {
                    id: main_column
                    visible: !root.grid_layout
                    width: scroller.width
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
                            selected: item_row.index === root.selected && !root.menu_shown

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
                                        root.open_menu(item_row.modelData);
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

                TrayInlineMenu {
                    id: menu_view
                    Layout.fillWidth: true
                    visible: root.menu_shown
                    classic: !root.reticle_layout
                    st: root.st
                    title: root.menu_title
                    rows: root.menu_rows
                    selected: root.menu_selected
                    onActivated: index => root.menu_activate(index)
                }
            }
        }

        ScrollCue {
            id: scroll_cue
            target: scroller
        }
    }
}
