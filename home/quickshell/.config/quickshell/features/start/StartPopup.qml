import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.ui.menu
import qs.theme
import qs.features.settings
import qs.features.power
import qs.features.launcher
import qs.styles.snes.popups as Snes
import qs.styles.ps2.widgets as Ps2
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import qs.styles.peak.widgets as Peak

Popup {
    id: root

    popup_name: "start"
    preferred_width: Pickers.island_min_width
    fit_island: true
    min_width: Pickers.island_min_width
    title_value: root.peak_active ? (root.confirm ? "CONFIRM" : root.actions.length + " ACTIONS") : ""
    title_status: root.peak_active || root.st.title_status
    footer_override: root.peak_active ? (root.confirm ? "y/Enter confirm · n/Esc back" : "j/k move · h/l session · Enter run · 1-" + root.actions.length + " pick · q close") : ""
    footer_hint: root.confirm ? "y/Enter confirm · n/Esc back" : "j/k move · gg/G first/last · Enter run · 1-" + root.actions.length + " pick · q close"
    body_height: content.implicitHeight + 24
    jumps_enabled: !root.confirm
    cursor_state: root.selected
    wheel_steps: !root.confirm
    onWheel_stepped: (dir, horizontal) => {
        if (!horizontal) root.selected = root.clamp_index(root.selected, dir, 0, root.actions.length);
    }

    // Rows past the first two are Power actions, in Power.actions order.
    readonly property var actions: ["Apps", "Settings"].concat(Power.actions.map(a => Power.labels[a]))
    readonly property var keys: root.actions.map((a, i) => String(i + 1))
    readonly property var glyphs: ["󰣇", "󰒓"].concat(Power.actions.map(a => Power.glyphs[a]))
    readonly property var glyph_colors: [Style.pal.green, Style.pal.secondary].concat(Power.actions.map(a => Power.color(a, root.st)))

    // The action rows' geometry, shared with the PS2 rail that lights the selected row.
    readonly property real content_margin: 12
    readonly property real row_height: Style.px(28)
    readonly property real row_gap: 4

    // The console styles keep their own menus; Peak's rows and session buttons show only where none is set.
    readonly property bool peak_active: Style.popup_layout === "peak" && root.st.console_views === ""

    property int selected: 0
    property bool confirm: false

    readonly property bool is_open: Popups.open_name === "start"
    onIs_openChanged: if (is_open) {
        selected = 0;
        confirm = false;
    }
    search_enabled: !root.confirm
    search_rows: root.actions
    search_cursor: root.selected
    onSearch_select: index => root.selected = index
    onJump_first: root.selected = 0
    onJump_last: root.selected = root.actions.length - 1

    function choose(index) {
        ThemeAudio.play("confirm");
        selected = index;
        if (index === 0) Pickers.open("apps", Popups.open_anchor, Popups.open_color, Popups.open_screen_name, "start");
        else if (index === 1) SettingsNav.open("");
        else confirm = true;
    }

    function run(index) {
        if (index >= 2) Power.run(Power.actions[index - 2]);
        Popups.close();
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.content_margin
        implicitHeight: root.confirm ? confirm_row.implicitHeight + (root.peak_active ? confirm_ruler.height + Style.px(10) : 0) : (root.peak_active ? peak_view.implicitHeight : menu_view.active ? menu_view.implicitHeight : actions_col.implicitHeight)
        focus: true

        Loader {
            active: root.st.console_views === "ps2"
            anchors.fill: parent
            anchors.margins: -root.content_margin
            z: -2
            visible: !root.confirm
            sourceComponent: Ps2.Rail {
                lit_y: root.content_margin + root.selected * (root.row_height + root.row_gap)
                lit_h: root.row_height
            }
        }

        Keys.onPressed: event => {
            const before = root.cursor_key();
            if (root.confirm) {
                confirm_row.handle_key(event);
                return;
            }
            if (event.key === Qt.Key_J) {
                root.selected = root.wrap_index(root.selected, 1, 0, root.actions.length);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_K) {
                root.selected = root.wrap_index(root.selected, -1, 0, root.actions.length);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (root.peak_active && root.selected >= 2 && (event.key === Qt.Key_H || event.key === Qt.Key_L)) {
                // Along the session row only; the two launch rows have nothing beside them.
                root.selected = Math.max(2, Math.min(root.actions.length - 1, root.selected + (event.key === Qt.Key_L ? 1 : -1)));
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.choose(root.selected);
                event.accepted = true;
            } else if (!(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier)) && root.keys.indexOf(event.text) >= 0) {
                root.choose(root.keys.indexOf(event.text));
                event.accepted = true;
            }
        }

        PeakStart {
            id: peak_view
            visible: root.peak_active && !root.confirm
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            labels: root.actions
            keys: root.keys
            glyphs: root.glyphs
            selected: root.selected
            onPicked: index => root.choose(index)
        }

        Peak.TickRuler {
            id: confirm_ruler
            visible: root.peak_active && root.confirm
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
        }

        ColumnLayout {
            id: actions_col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: root.row_gap
            visible: !root.confirm && !menu_view.active && !root.peak_active

            Repeater {
                model: root.actions

                MenuRow {
                    id: row
                    required property int index
                    required property string modelData

                    Layout.fillWidth: true
                    height: root.row_height
                    base_radius: 6
                    selected: index === root.selected
                    key: root.keys[row.index]
                    slot: row.index + 1

                    Loader {
                        anchors.fill: parent
                        z: -1
                        sourceComponent: ({ ps2: ps2_block })[root.st.console_views] || null

                        Component {
                            id: ps2_block
                            Ps2.Block {
                                selected: row.selected
                            }
                        }
                    }

                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 8 + row.inset
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            text: root.glyphs[row.index]
                            color: row.fg(root.glyph_colors[row.index])
                            font.family: root.st.font_family
                            font.pixelSize: root.st.font_size
                        }

                        RowLabel {
                            label: row.modelData
                            color: row.fg(root.st.text_fg)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.font_size
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.choose(row.index)
                    }
                }
            }
        }

        // Console menus replace the action rows.
        Loader {
            id: menu_view
            readonly property Component view: ({ nes: nes_menu, snes: snes_menu })[root.st.console_views] || null
            active: !!view
            visible: !root.confirm
            anchors.left: parent.left
            anchors.right: parent.right
            sourceComponent: view
        }

        Component {
            id: nes_menu
            NesMenu {
                popup: root
            }
        }

        Component {
            id: snes_menu
            Snes.SnesStartView {
                labels: root.actions
                keys: root.keys
                selected: root.selected
                onPicked: index => root.choose(index)
            }
        }

        PowerConfirm {
            id: confirm_row
            anchors.horizontalCenter: root.peak_active ? undefined : parent.horizontalCenter
            anchors.left: root.peak_active ? parent.left : undefined
            anchors.right: root.peak_active ? parent.right : undefined
            anchors.top: root.peak_active ? confirm_ruler.bottom : parent.top
            anchors.topMargin: root.peak_active ? Style.px(10) : 0
            visible: root.confirm
            st: root.st
            action: root.selected >= 2 ? Power.actions[root.selected - 2] : ""
            onConfirmed: root.run(root.selected)
            onCancelled: root.confirm = false
        }
    }
}
