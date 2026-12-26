import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.ui.menu
import qs.theme
import qs.styles.snes.popups as Snes
import qs.styles.ps2.widgets as Ps2
import qs.features.clock
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio

Popup {
    id: root

    popup_name: "updates"
    preferred_width: 520
    title_value: root.reticle_active ? UpdatesState.total + " PENDING" : ""
    title_status: root.reticle_active || root.st.title_status
    footer_override: root.reticle_active ? "Tab/[ ] views · hjkl move · gg/G ends · u update · r refresh · t reminders · q close" : ""
    fit_island: true
    // A fit_island popup takes its width from min_width, not preferred_width. Reticle's three action buttons and its
    // two-column list need more than the narrow plain list does.
    min_width: root.reticle_active ? 560 : 400
    body_height: content.implicitHeight + 24
    key_help: "Tab/[ ] views · " + (root.grid_columns > 0 ? "hjkl" : "j/k") + " move · gg/G ends · r refresh · u upgrade · t " + (UpdatesState.reminders_off ? "reminders on" : "reminders off") + " · q close"

    readonly property int content_height: Style.px(320)
    readonly property bool nes: root.st.console_views === "nes"
    readonly property bool reticle_layout: Style.popup_layout === "reticle"
    readonly property bool reticle_active: root.reticle_layout && root.st.console_views === ""
    sub_views: root.nes ? ["Official x" + UpdatesState.official.length, "AUR x" + UpdatesState.aur.length] : ["Official (" + UpdatesState.official.length + ")", "AUR (" + UpdatesState.aur.length + ")"]
    jumps_enabled: true
    cursor_state: root.selected
    wheel_steps: true
    onWheel_stepped: (dir, horizontal) => {
        if (horizontal || root.current_list.length === 0) return;
        root.selected = root.clamp_index(root.selected, dir, 0, root.current_list.length);
        root.reveal(root.selected);
    }
    readonly property var current_list: root.current_sub === 0 ? UpdatesState.official : UpdatesState.aur

    property int selected: 0

    function reveal(index) {
        if (root.reticle_active) reticle_view.reveal(index);
        else if (list_view.item && list_view.item.reveal) list_view.item.reveal(index);
        else row_list.positionViewAtIndex(index, ListView.Contain);
    }
    readonly property bool ps2: root.st.console_views === "ps2"

    readonly property bool is_open: Popups.open_name === "updates"
    onIs_openChanged: if (is_open) {
        root.selected = 0;
        UpdatesState.refresh_if_due();
    }

    onCurrent_listChanged: root.selected = Math.max(0, Math.min(root.selected, root.current_list.length - 1))
    onCurrent_subChanged: root.selected = 0
    search_enabled: true
    search_rows: root.current_list.map(p => p.name)
    search_cursor: root.selected
    onSearch_select: index => {
        root.selected = index;
        root.reveal(index);
    }
    onJump_first: root.go_first()
    onJump_last: root.go_last()

    // A console grid view exposes its column count; with more than one column, j/k move by rows and h/l along a row.
    readonly property int grid_columns: root.reticle_active ? reticle_view.columns : list_view.item && list_view.item.columns > 1 ? list_view.item.columns : 0

    // The step itself is grid_index, which stops at the edges and lands on the last item from the row above a short last row.
    function move_in_grid(dx, dy) {
        const next = root.grid_index(root.selected, dx, dy, root.current_list.length, root.grid_columns, 0);
        if (next === root.selected) return;
        root.selected = next;
        root.reveal(next);
    }

    function move_selected(delta) {
        if (root.current_list.length === 0) return;
        root.selected = root.wrap_index(root.selected, delta, 0, root.current_list.length);
        root.reveal(root.selected);
    }

    function go_first() {
        root.selected = 0;
        root.reveal(root.selected);
    }

    function go_last() {
        root.selected = Math.max(0, root.current_list.length - 1);
        root.reveal(root.selected);
    }

    function run_selected_upgrade() {
        ThemeAudio.play("confirm");
        Popups.after_close(UpdatesState.run_upgrade);
    }

    function handle_key(event) {
        const before = root.cursor_key();
        if (root.grid_columns > 0 && !(event.modifiers & Qt.ControlModifier) && [Qt.Key_H, Qt.Key_J, Qt.Key_K, Qt.Key_L].includes(event.key)) {
            if (root.current_list.length > 0) {
                const dx = event.key === Qt.Key_L ? 1 : event.key === Qt.Key_H ? -1 : 0;
                const dy = event.key === Qt.Key_J ? 1 : event.key === Qt.Key_K ? -1 : 0;
                root.move_in_grid(dx, dy);
                root.play_if_moved(before);
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_J) {
            root.move_selected(1);
            root.play_if_moved(before);
            event.accepted = true;
        } else if (event.key === Qt.Key_K) {
            root.move_selected(-1);
            root.play_if_moved(before);
            event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            UpdatesState.refresh();
            ThemeAudio.play("confirm");
            event.accepted = true;
        } else if (event.key === Qt.Key_T) {
            UpdatesState.toggle_reminders();
            ThemeAudio.play("confirm");
            event.accepted = true;
        } else if (event.key === Qt.Key_U || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.run_selected_upgrade();
            event.accepted = true;
        }
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: root.reticle_active ? reticle_view.implicitHeight : main_column.implicitHeight
        focus: true

        Keys.onPressed: event => root.handle_key(event)

        ReticleUpdates {
            id: reticle_view
            visible: root.reticle_active
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            total: UpdatesState.total
            official: UpdatesState.official
            aur: UpdatesState.aur
            sub: root.current_sub
            items: root.current_list
            selected: root.selected
            reminders_off: UpdatesState.reminders_off
            status: UpdatesState.checking ? "Checking..." : UpdatesState.error ? "Check failed" : UpdatesState.last_checked > 0 ? TimeFormat.format(new Date(UpdatesState.last_checked)) : "Never checked"
            status_warn: UpdatesState.error !== "" && !UpdatesState.checking
            error: UpdatesState.checking ? "" : UpdatesState.error
            onSub_picked: index => {
                root.current_sub = index;
                root.selected = 0;
                reticle_view.reveal(0);
                ThemeAudio.play("cursor");
            }
            onItem_picked: index => {
                root.selected = index;
                ThemeAudio.play("cursor");
            }
            onUpdate_all: root.run_selected_upgrade()
            onRefresh: {
                UpdatesState.refresh();
                ThemeAudio.play("confirm");
            }
            onReminders: {
                UpdatesState.toggle_reminders();
                ThemeAudio.play("confirm");
            }
        }

        // A grid of one column so a style can seat the tabs above the list (NES) instead of under it.
        GridLayout {
            id: main_column
            columns: 1
            visible: !root.reticle_active
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            rowSpacing: root.nes ? 8 : 6

            Loader {
                Layout.row: 0
                active: root.ps2
                visible: active
                Layout.fillWidth: true
                sourceComponent: Row {
                    spacing: 8

                    Text {
                        text: UpdatesState.total
                        color: Style.pal.fg_strong
                        font.family: root.st.font_family
                        font.pixelSize: root.st.font_size * 2
                        font.weight: Font.ExtraLight
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0

                        Text {
                            text: UpdatesState.total === 1 ? "block" : "blocks"
                            color: Style.pal.primary_light
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 1.2
                        }

                        Text {
                            text: UpdatesState.official.length + " official · " + UpdatesState.aur.length + " AUR"
                            color: root.st.text_muted
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                        }
                    }
                }
            }

            Flow {
                Layout.row: 1
                Layout.fillWidth: true
                spacing: 8

                Text {
                    visible: !root.ps2
                    width: Math.min(implicitWidth, parent.width)
                    text: root.nes ? "UPDATES x" + UpdatesState.total : UpdatesState.total + " update" + (UpdatesState.total === 1 ? "" : "s") + " · " + UpdatesState.official.length + " official, " + UpdatesState.aur.length + " AUR"
                    color: root.st.text_fg
                    font.family: root.st.font_family
                    font.pixelSize: root.st.font_size
                    font.bold: true
                    elide: Text.ElideRight
                }

                Text {
                    width: Math.min(implicitWidth, parent.width)
                    elide: Text.ElideRight
                    text: UpdatesState.checking ? "Checking…" : UpdatesState.error ? UpdatesState.error : UpdatesState.reminders_off ? "Reminders off · t turns them on" : (UpdatesState.last_checked > 0 ? "Checked " + TimeFormat.format(new Date(UpdatesState.last_checked)) : "Never checked")
                    color: UpdatesState.error && !UpdatesState.checking ? Style.pal.warning : root.st.text_muted
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                }
            }

            Item {
                Layout.row: 3
                Layout.fillWidth: true
                // The NES inventory is as tall as its rows and description; the other views fill a fixed height.
                Layout.preferredHeight: !root.nes ? root.content_height : list_view.item ? list_view.item.implicitHeight : Math.max(Style.px(52), empty_text.implicitHeight + 16)

                Text {
                    id: empty_text
                    anchors.centerIn: parent
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: root.current_list.length === 0
                    // A retry keeps the last error until both commands finish, so NES puts the running check first.
                    readonly property bool retrying: root.nes && UpdatesState.checking
                    text: empty_text.retrying ? "Checking…" : UpdatesState.error ? UpdatesState.error : "Up to date"
                    color: UpdatesState.error && !empty_text.retrying ? Style.pal.warning : root.st.text_dim
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-1)
                }

                // Console grids replace the package list.
                Loader {
                    id: list_view
                    anchors.fill: parent
                    readonly property Component view: ({ nes: nes_inventory, snes: snes_inventory, ps1: ps1_item_box })[root.st.console_views] || null
                    active: !!view && root.current_list.length > 0
                    visible: active
                    sourceComponent: view
                }

                Component {
                    id: nes_inventory
                    NesInventory {
                        popup: root
                    }
                }

                Component {
                    id: snes_inventory
                    Snes.SnesInventory {
                        items: root.current_list
                        selected: root.selected
                        aur: root.current_sub === 1
                        onClicked: index => {
                            root.selected = index;
                            ThemeAudio.play("cursor");
                        }
                    }
                }

                Component {
                    id: ps1_item_box
                    Ps1ItemBox {
                        official: UpdatesState.official
                        aur: UpdatesState.aur
                        aur_active: root.current_sub === 1
                        selected: root.selected
                        onPicked: (aur, index) => {
                            root.current_sub = aur ? 1 : 0;
                            root.selected = index;
                            ThemeAudio.play("cursor");
                        }
                    }
                }

                ListView {
                    id: row_list
                    anchors.fill: parent
                    visible: root.current_list.length > 0 && !list_view.active
                    clip: true
                    spacing: 4
                    model: root.current_list
                    currentIndex: root.selected

                    // Rows too narrow for a typical name beside its versions put the versions on a second line.
                    readonly property bool stacked: row_list.width < row_metrics.advanceWidth("python-package-name 1.23.4-1 → 1.23.5-1") + 24 + (root.ps2 ? Style.px(20) + 10 : 0)

                    FontMetrics {
                        id: row_metrics
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-2)
                    }

                    delegate: MenuRow {
                        id: update_row
                        required property var modelData
                        required property int index

                        width: row_list.width
                        height: row_list.stacked ? Math.max(Style.px(30), row_text.implicitHeight + 8) : Style.px(30)
                        selected: update_row.index === root.selected

                        Loader {
                            id: save_icon
                            active: root.ps2
                            x: 8 + update_row.inset
                            anchors.verticalCenter: parent.verticalCenter
                            sourceComponent: Ps2.SaveCube {
                                width: Style.px(20)
                                letter: update_row.modelData.name.charAt(0)
                                color: root.current_sub === 0 ? Style.pal.primary : Style.pal.secondary_strong
                                selected: update_row.selected
                            }
                        }

                        GridLayout {
                            id: row_text
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 8 + update_row.inset + (save_icon.active ? save_icon.width + 10 : 0)
                            anchors.rightMargin: 8 + update_row.key_space
                            columns: row_list.stacked ? 1 : 2
                            columnSpacing: 8
                            rowSpacing: 0

                            RowLabel {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                                label: update_row.modelData.name
                                color: update_row.fg(root.st.text_fg)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-2)
                            }

                            // One elided Text so long versions shrink from the left and keep the new version visible.
                            Text {
                                Layout.fillWidth: row_list.stacked
                                Layout.maximumWidth: row_list.stacked ? row_text.width - 8 : row_list.width * 0.6
                                Layout.leftMargin: row_list.stacked ? 8 : 0
                                elide: Text.ElideLeft
                                textFormat: Text.StyledText
                                text: update_row.modelData.old + " → <font color=\"" + Style.pal.yellow + "\">" + update_row.modelData.new + "</font>"
                                color: update_row.fg(root.st.text_muted)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-3)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.selected = update_row.index;
                                ThemeAudio.play("cursor");
                            }
                        }
                    }
                }
            }

            TabRows {
                Layout.row: root.nes ? 2 : 4
                Layout.fillWidth: true
                // NES caps the row at its chips, which lines them up with the items' left edge instead of centering them.
                Layout.maximumWidth: root.nes ? Math.ceil(label_needs.reduce((sum, w) => sum + w + spacing, 0)) : Number.POSITIVE_INFINITY
                chips: true
                labels: root.sub_views
                current: root.current_sub
                onPicked: index => {
                    root.current_sub = index;
                    root.selected = 0;
                    ThemeAudio.play("cursor");
                }
            }

            MenuFooter {
                Layout.row: 5
                Layout.topMargin: root.nes ? 4 : 0
                Layout.fillWidth: true
                wrap: true
                // NES lists the panel's main key too, so upgrading is not found only through help.
                text: root.nes ? "? help · u upgrade · q close" : root.help_hint
            }
        }
    }
}
