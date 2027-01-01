import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.core
import qs.theme
import qs.ui
import qs.ui.effects
import qs.features.bar.looks as Looks
import qs.styles.nes.widgets as Nes
import qs.features.bar
import qs.features.windows
import "../../../core/SpecialWorkspaces.js" as Special

Item {
    id: root

    property string screen_name: ""
    property bool compact: false
    property int bar_height: 30
    // Set by Bar.qml on a left or right bar: the workspaces stack as a column.
    property bool vertical: false
    // Set by Bar.qml: the edge of the bar this sits on, which keys the last buffer's fill in LualineState. Empty until then.
    property string bar_edge: ""

    // Looks that draw their own row or column (a WorkspaceLook each), by workspace_art value. The pills below draw the rest: "", "dots" and "qblock".
    readonly property var looks: ({
        tubes: tubes_look, lcd: lcd_look, map: map_look, slots: slots_look, cells: cells_look, buffers: buffers_look, constellation: constellation_look, slimes: slimes_look,
        party: party_look, materia: materia_look, ps2: ps2_look, diamonds: diamonds_look, squares: squares_look, doors: doors_look, brackets: brackets_look, capsules: capsules_look,
        keycaps: keycaps_look, folders: folders_look, stacks: stacks_look, slider: slider_look, swell: swell_look, spotlight: spotlight_look, tabs: tabs_look, spines: spines_look,
        iris: iris_look, podium: podium_look, tide: tide_look
    })
    readonly property Component look: root.looks[Style.workspace_art] || null
    // Where every plain-pill read comes from: the owning style's pills when a named set is borrowed, a plain round pill in the host's colours when "Pills" is picked over a style whose own look is an art or pill set, else the host itself. A style whose own look is "" keeps its own pills. Style.styles holds each style in the current palette, typed like the Style exports.
    readonly property var pill_tokens: {
        const owner = Style.workspace_pill_owners[Style.workspace_art];
        if (owner) return owner === Style.name ? Style : Style.resolve(Style.styles[owner]);
        if (Style.workspace_art === "" && Style.base_active.workspace_art !== "") return Style.resolve(Object.assign({}, Style.active, Style.plain_pill_shape));
        return Style;
    }
    // Mario ? blocks; the focused workspace is the one already hit.
    readonly property bool qblock: Style.workspace_art === "qblock"
    readonly property int icon_size: root.compact ? 16 : 19
    readonly property int pill_height: root.pill_tokens.bar_pill_height > 0 ? root.pill_tokens.bar_pill_height - (root.compact ? 4 : 0) : root.compact ? 20 : 22

    implicitWidth: row.implicitWidth
    // A look that draws its own lualine section fill, so a translucent island leaves its colour out from behind it.
    readonly property bool lualine_fill: !!look_loader.item && look_loader.item.lualine_fill
    // Dots are shorter than pills; the row keeps the pill height so it stays centered.
    implicitHeight: root.pill_tokens.bar_workspace_dot.a > 0 && !root.vertical ? Math.max(row.implicitHeight, root.pill_height) : row.implicitHeight

    // Workspace ids Hyprland reports on this screen, read with hyprctl.
    readonly property var hypr_ids: WindowState.hypr_workspaces.filter(w => w.id > 0 && w.monitor === root.screen_name).map(w => w.id)

    readonly property var workspace_list: {
        const list = Hyprland.workspaces.values.filter(w => w.id > 0 && w.monitor && w.monitor.name === root.screen_name);
        const known = list.map(w => w.id);
        // Quickshell can miss existing workspaces (persistent ones at login) and QML cannot make it re-list them.
        for (const id of root.hypr_ids) {
            if (known.indexOf(id) < 0) list.push({ id: id, name: String(id), focused: false, active: false, monitor: { name: root.screen_name }, lastIpcObject: {} });
        }
        list.sort((a, b) => a.id - b.id);
        return list.concat(JSON.parse(root.special_names).map(name => Hyprland.workspaces.values.find(w => w.name === name)).filter(w => w));
    }

    // The special workspaces with windows that this bar lists, as JSON: a string changes only when its text does, so a window opening elsewhere does not rebuild workspace_list and every art drawn from it.
    readonly property string special_names: JSON.stringify(SpecialState.names_on(Hyprland.workspaces.values.filter(w => Special.is_special(w.name) && WindowState.windows_on(w).length > 0).map(w => w.name), root.screen_name, BarSettings.hidden_specials))
    // The listed special workspace that is open on this screen, "" for none.
    readonly property string open_special: SpecialState.open_among(JSON.parse(root.special_names), root.screen_name)

    // Every art reads an entry's state here, not from the workspace, which does not know about an open special one.
    function is_focused(ws) {
        return Special.entry_state(ws, root.open_special).focused;
    }

    function is_active(ws) {
        return Special.entry_state(ws, root.open_special).active;
    }

    // Muted but opaque: several arts set their own alpha on the mark, which would undo a translucent one.
    readonly property color hidden_mark: Qt.tint(Theme.bg_surface, Qt.alpha(Theme.theme_accent, 0.45))

    // The colour a special workspace's entry wears in every art; transparent for a normal workspace, which keeps the art's own colours.
    function mark_color(ws) {
        return !Special.is_special(ws.name) ? Qt.rgba(0, 0, 0, 0) : root.is_focused(ws) ? Theme.theme_secondary : root.hidden_mark;
    }

    // The "shown, not focused" colour of some styles is the open special workspace's own yellow. Under an open one it is muted, so the two do not both read as focused.
    function shown_color(color) {
        return root.open_special !== "" ? Qt.alpha(color, 0.4) : color;
    }

    // Whether a window on this entry's workspace asked for attention and nobody has looked yet (AttentionState), or false while the setting is off.
    function is_attention(ws) {
        return AttentionState.is_marked(ws);
    }

    function label_of(ws) {
        return Special.is_special(ws.name) ? Special.letter(ws.name) : String(ws.id);
    }

    function open_workspace(ws) {
        if (Special.is_special(ws.name)) root.eval_in_place(Special.toggle_lua(ws.name, root.screen_name));
        else Hyprland.dispatch("hl.dsp.focus({ workspace = '" + ws.id + "' })");
    }

    function windows_on(ws) {
        return WindowState.windows_on(ws);
    }

    // By name for a special workspace, since Quickshell gives them all the id -1.
    function key_of(ws) {
        return Special.is_special(ws.name) ? ws.name : String(ws.id);
    }

    readonly property var workspace_by_key: root.workspace_list.reduce((map, w) => { map[root.key_of(w)] = w; return map; }, ({}))

    // Pills, and looks that animate, are keyed by workspace so a change does not rebuild the whole row.
    readonly property alias workspace_keys: pill_keys

    // The fallback covers the moment a key outlives its workspace.
    function entry_of(key) {
        return root.workspace_by_key[key] || ({ id: Number(key) || -1, name: key, focused: false, active: false, lastIpcObject: {} });
    }

    Looks.KeyedModel {
        id: pill_keys
    }

    function sync_pills() {
        pill_keys.sync(root.workspace_list.map(root.key_of));
    }

    onWorkspace_listChanged: root.sync_pills()
    Component.onCompleted: root.sync_pills()

    function class_of(toplevel) {
        if (toplevel.wayland && toplevel.wayland.appId) return toplevel.wayland.appId;
        return (toplevel.lastIpcObject && toplevel.lastIpcObject.class) || "";
    }

    function name_of(toplevel) {
        const cls = root.class_of(toplevel);
        const entry = cls ? DesktopEntries.heuristicLookup(cls) : null;
        return entry && entry.name ? entry.name : cls ? cls.split(".").pop() : "window";
    }

    // Runs dispatches in one eval, holding cursor:no_warps and restoring the configured value, so the pointer stays on the bar.
    function eval_in_place(dispatches) {
        const lua = "local nw = hl.get_config('cursor.no_warps'); " +
            "hl.config({ cursor = { no_warps = true } }); " +
            "pcall(function() " + dispatches + " end); " +
            "hl.config({ cursor = { no_warps = nw == true } })";
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    // An app icon's click, in every art: shows its workspace and focuses its window. In an open special workspace, the icon of the window that already has the focus hides it.
    function focus_toplevel(ws_id, address) {
        if (!/^[0-9a-fA-F]+$/.test(address || "")) return;
        const focus_window = "hl.dispatch(hl.dsp.focus({ window = 'address:0x" + address + "' }))";
        const name = ((WindowState.find(address) || {}).workspace || {}).name;
        if (!Special.is_special(name)) {
            root.eval_in_place("hl.dispatch(hl.dsp.focus({ workspace = '" + ws_id + "' })); " + focus_window);
            return;
        }
        const toggle = Special.toggle_lua(name, root.screen_name);
        if (name !== root.open_special) root.eval_in_place(toggle + "; " + focus_window);
        else root.eval_in_place(address === WindowState.active_address ? toggle : focus_window);
    }

    WheelStepper {
        id: wheel_stepper
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            // Whole notches only: a high-resolution wheel or a touchpad sends many small events for one.
            const notches = wheel_stepper.consume_event(wheel);
            if (notches !== 0) Hyprland.dispatch("hl.dsp.focus({ workspace = 'e" + (notches > 0 ? "-" : "+") + Math.abs(notches) + "' })");
        }
    }

    // Fills the slot's Item; the Repeater's one-entry model supplies workspace_id and slot_radius as required properties.
    component RowDropTarget: WorkspaceDropTarget {
        required property real slot_radius

        anchors.fill: parent
        radius: slot_radius
    }

    // The icon the looks repeat per window; each sets its own glyph size.
    readonly property Component row_icon: Component {
        WorkspaceIcon {
            id: row_entry
            required property int index

            host: root
            workspace_id: row_entry.toplevel && row_entry.toplevel.workspace ? row_entry.toplevel.workspace.id : 0
        }
    }

    readonly property Component row_drop_target: Component {
        RowDropTarget {}
    }

    Component {
        id: lcd_look
        Looks.LcdCells { host: root }
    }

    Component {
        id: tubes_look
        Looks.TubeBank { host: root }
    }

    Component {
        id: keycaps_look
        Looks.Keycaps { host: root }
    }

    Component {
        id: folders_look
        Looks.Folders { host: root }
    }

    Component {
        id: stacks_look
        Looks.Stacks { host: root }
    }

    Component {
        id: slider_look
        Looks.Slider { host: root }
    }

    Component {
        id: swell_look
        Looks.Swell { host: root }
    }

    Component {
        id: spotlight_look
        Looks.Spotlight { host: root }
    }

    Component {
        id: tabs_look
        Looks.Tabs { host: root }
    }

    Component {
        id: spines_look
        Looks.Spines { host: root }
    }

    Component {
        id: iris_look
        Looks.Iris { host: root }
    }

    Component {
        id: podium_look
        Looks.Podium { host: root }
    }

    Component {
        id: tide_look
        Looks.Tide { host: root }
    }

    Component {
        id: map_look
        Looks.SnesPath { host: root }
    }

    Component {
        id: slots_look
        Looks.Ps1Tiles { host: root }
    }

    Component {
        id: cells_look
        Looks.ReticleCells { host: root }
    }

    Component {
        id: buffers_look
        Looks.NeovimBuffers { host: root }
    }

    Component {
        id: constellation_look
        Looks.OasisSky { host: root }
    }

    Component {
        id: slimes_look
        Looks.NesSlimes { host: root }
    }

    Component {
        id: party_look
        Looks.GameboyParty { host: root }
    }

    Component {
        id: materia_look
        Looks.Ff7Materia { host: root }
    }

    Component {
        id: ps2_look
        Looks.Ps2Blocks { host: root }
    }

    Component {
        id: diamonds_look
        Looks.TieVector { host: root }
    }

    Component {
        id: squares_look
        Looks.HalflifeHud { host: root }
    }

    Component {
        id: doors_look
        Looks.MetroidDoors { host: root }
    }

    Component {
        id: brackets_look
        Looks.TerminalKeys { host: root }
    }

    Component {
        id: capsules_look
        Looks.ModernCapsules { host: root }
    }

    // A Grid, not a Row, so one tree serves both orientations: a single row, or a single column with every pill centred across it. Horizontal sets rows: 1 and leaves columns at -1; a large columns value adds phantom column spacing.
    Grid {
        id: row
        columns: root.vertical ? 1 : -1
        rows: root.vertical ? -1 : 1
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        spacing: root.pill_tokens.bar_workspace_gap > 0 ? root.pill_tokens.bar_workspace_gap - (root.compact ? 2 : 0) : root.compact ? 6 : 8

        Loader {
            id: look_loader
            active: !!root.look
            visible: active
            sourceComponent: root.look
        }

        Repeater {
            model: root.look ? null : pill_keys

            Rectangle {
                id: pill
                required property string ws_key
                readonly property var modelData: root.entry_of(pill.ws_key)
                readonly property bool focused: root.is_focused(pill.modelData)
                readonly property bool active: root.is_active(pill.modelData)
                readonly property color mark: root.mark_color(pill.modelData)
                readonly property bool special: pill.mark.a > 0
                readonly property bool attention: root.is_attention(pill.modelData)

                readonly property bool is_empty: pill.toplevels.length === 0
                readonly property var toplevels: WindowState.windows_on(modelData)
                readonly property bool dot: !root.qblock && pill.is_empty && !pill.active && root.pill_tokens.bar_workspace_dot.a > 0

                // Hovered dots grow and light a core, the only hint they can be clicked.
                readonly property bool dot_hovered: pill_hover.hovered || dot_hover.hovered
                property real dot_size: pill.dot_hovered ? 11 : 7
                Behavior on dot_size {
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                // Vertical pills are as wide as a round pill is tall and grow along the bar with their icons.
                readonly property int along_padding: (pill.active ? 22 : 12) + root.pill_tokens.bar_pill_pad * 2
                height: root.vertical ? (pill.dot ? 11 : pill.is_empty ? root.pill_height : icons.implicitHeight + pill.along_padding) : pill.dot ? 11 : root.pill_height
                width: root.vertical ? (pill.dot ? 11 : root.pill_height) : pill.is_empty ? pill.height : icons.implicitWidth + pill.along_padding
                radius: root.qblock ? 0 : pill.height / 2
                antialiasing: pill.radius > 0
                color: root.qblock || pill.dot ? "transparent" : pill.special ? pill.mark : pill.focused ? root.pill_tokens.bar_workspace_focused : pill.active ? (Qt.colorEqual(root.pill_tokens.bar_workspace_active, Theme.theme_secondary) ? root.shown_color(root.pill_tokens.bar_workspace_active) : root.pill_tokens.bar_workspace_active) : root.pill_tokens.bar_workspace_idle
                border.width: !root.qblock && root.pill_tokens.bar_workspace_ring.a > 0 ? 1 : 0
                border.color: root.pill_tokens.bar_workspace_ring

                Behavior on width {
                    NumberAnimation { duration: 280; easing.type: Easing.InOutCubic }
                }
                Behavior on height {
                    enabled: root.vertical
                    NumberAnimation { duration: 280; easing.type: Easing.InOutCubic }
                }
                Behavior on color {
                    ColorAnimation { duration: 280; easing.type: Easing.InOutCubic }
                }

                Loader {
                    anchors.fill: parent
                    active: root.qblock
                    sourceComponent: Nes.QBlock {
                        kind: pill.focused ? "hit" : "q"
                        show_mark: pill.is_empty
                        tone: pill.mark
                    }
                }

                Rectangle {
                    visible: !root.qblock && pill.focused && !pill.special && root.pill_tokens.bar_workspace_shade.a > 0
                    anchors.fill: parent
                    radius: pill.radius
                    gradient: Gradient {
                        GradientStop { position: 0; color: root.pill_tokens.bar_workspace_shade }
                        GradientStop { position: 1; color: root.pill_tokens.bar_workspace_focused }
                    }
                }

                Sheen {
                    color_top: !root.qblock && !pill.dot ? root.pill_tokens.sheen : "transparent"
                    corner: pill.radius
                }

                // The dot is drawn inside a fixed 11px slot, so growing it moves nothing else.
                Rectangle {
                    visible: pill.dot
                    anchors.centerIn: parent
                    width: pill.dot_size
                    height: width
                    radius: width / 2
                    color: root.pill_tokens.bar_workspace_dot
                }

                Rectangle {
                    visible: pill.dot && opacity > 0
                    anchors.centerIn: parent
                    width: 5
                    height: 5
                    radius: 2.5
                    color: root.pill_tokens.bar_workspace_focused
                    opacity: pill.dot_hovered ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Theme.fg_core
                    opacity: !pill.dot && !pill.active && pill_hover.hovered ? 0.1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: 150 }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.open_workspace(pill.modelData)
                }

                AttentionDot {
                    visible: pill.attention
                    x: pill.width - width + 1
                    y: -1
                    size: root.compact ? 5 : 6
                }

                // A dot is dropped on through its full hit area, not just the 11px slot.
                WorkspaceDropTarget {
                    anchors.fill: parent
                    anchors.leftMargin: pill.dot ? (root.vertical ? -(root.bar_height - Style.bar_capsule - pill.width) / 2 : -row.spacing / 2) : 0
                    anchors.rightMargin: anchors.leftMargin
                    anchors.topMargin: pill.dot ? (root.vertical ? -row.spacing / 2 : -(root.bar_height - Style.bar_capsule - pill.height) / 2) : 0
                    anchors.bottomMargin: anchors.topMargin
                    z: 2
                    workspace_id: pill.modelData.id
                    radius: pill.dot ? 4 : pill.radius
                }

                HoverHandler {
                    id: pill_hover
                }

                // A dot's hit area: the capsule's height, out to half the gap on each side.
                Item {
                    visible: pill.dot
                    x: root.vertical ? (pill.width - width) / 2 : -row.spacing / 2
                    y: root.vertical ? -row.spacing / 2 : (pill.height - height) / 2
                    width: root.vertical ? root.bar_height - Style.bar_capsule : pill.width + row.spacing
                    height: root.vertical ? pill.height + row.spacing : root.bar_height - Style.bar_capsule

                    HoverHandler {
                        id: dot_hover
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.open_workspace(pill.modelData)
                    }
                }

                Grid {
                    id: icons
                    columns: root.vertical ? 1 : -1
                    rows: root.vertical ? -1 : 1
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        // Addresses, so an icon outlives any other window's change.
                        model: ScriptModel {
                            values: pill.toplevels.map(toplevel => toplevel.address)
                        }

                        WorkspaceIcon {
                            host: root
                            workspace_id: pill.modelData.id
                            glyph: root.icon_size
                            icon_opacity: pill.special && !pill.focused ? 0.6 : 1
                            width: root.icon_size + 4
                            height: width
                        }
                    }
                }
            }
        }
    }
}
