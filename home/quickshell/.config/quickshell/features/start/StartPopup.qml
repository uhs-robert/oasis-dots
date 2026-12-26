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

Popup {
    id: root

    popup_name: "start"
    // The grid is 348 px of content plus 16 px side margins, 380 px in all (start-C): wider than the shared island width the other styles and the app picker use. A wider font scales it (grid_width_scale), or the style sets its own width (grid_widths).
    preferred_width: root.grid_active ? Style.grid_width("start", 348) : Pickers.island_min_width
    fit_island: true
    min_width: root.grid_active ? Style.grid_width("start", 348) : Pickers.island_min_width
    title_value: root.grid_active ? Style.grid_cased(root.confirm ? "Confirm" : root.actions.length + " actions") : ""
    title_status: root.grid_active || root.st.title_status
    footer_override: root.grid_active ? (root.confirm ? "y/Enter confirm · n/Esc back" : "j/k h/l move · Enter run · 1-" + root.actions.length + " pick · q close") : ""
    footer_hint: root.confirm ? "y/Enter confirm · n/Esc back" : (root.visor ? "j/k move · h/l session · gg/G first/last · Enter run · 1-" + root.actions.length + " pick · q close" : "j/k move · gg/G first/last · Enter run · 1-" + root.actions.length + " pick · q close")
    has_visor_view: true
    // The visor view fills the popup's column by itself; the other layouts keep a margin round them.
    readonly property real content_margin: root.visor ? 0 : 12
    body_height: content.implicitHeight + 2 * root.content_margin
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
    readonly property real row_height: Style.px(28)
    readonly property real row_gap: 4

    // The grid's rows and session buttons replace the style's own menu, a console style's included.
    readonly property bool grid_active: Style.grid

    property int selected: 0
    property bool confirm: false
    readonly property string selected_action: root.selected >= 2 ? Power.actions[root.selected - 2] : ""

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
        implicitHeight: visor_view.item ? visor_view.item.implicitHeight : root.confirm ? confirm_row.implicitHeight : (root.grid_active ? reticle_view.implicitHeight : menu_view.active ? menu_view.implicitHeight : actions_col.implicitHeight)
        focus: true

        Loader {
            active: root.st.console_views === "ps2" && !root.grid_active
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
                // Held or doubled, the Enter that opened the visor's question must not answer it (VisorStart.armed).
                const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                if (enter && visor_view.item && (event.isAutoRepeat || !visor_view.item.armed)) event.accepted = true;
                else confirm_row.handle_key(event);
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
            } else if ((root.grid_active || root.visor) && root.selected >= 2 && (event.key === Qt.Key_H || event.key === Qt.Key_L)) {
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

        Loader {
            id: visor_view
            active: root.visor
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            sourceComponent: VisorStart {
                labels: root.actions
                glyphs: root.glyphs
                selected: root.selected
                confirm: root.confirm
                action: root.selected_action
                searching: root.search_shown
                onPicked: index => root.choose(index)
                onConfirmed: confirm_row.confirm()
                onCancelled: confirm_row.cancel()
            }
        }

        ReticleStart {
            id: reticle_view
            visible: root.grid_active && !root.visor && !root.confirm
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            labels: root.actions
            keys: root.keys
            glyphs: root.glyphs
            selected: root.selected
            onPicked: index => root.choose(index)
        }

        ColumnLayout {
            id: actions_col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: root.row_gap
            visible: !root.confirm && !menu_view.active && !root.grid_active && !root.visor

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
            active: !!view && !root.grid_active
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
            anchors.horizontalCenter: root.grid_active ? undefined : parent.horizontalCenter
            anchors.left: root.grid_active ? parent.left : undefined
            anchors.right: root.grid_active ? parent.right : undefined
            anchors.top: parent.top
            // Hidden under the visor view, which draws the question itself; this still takes its keys.
            visible: root.confirm && !root.visor
            st: root.st
            grid: root.grid_active
            action: root.selected_action
            onConfirmed: root.run(root.selected)
            onCancelled: root.confirm = false
        }
    }
}
