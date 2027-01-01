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
import qs.styles.ff7.widgets as Ff7
import qs.styles.gameboy.widgets as Gameboy
import qs.styles.metroid.widgets as Metroid
import qs.features.bar.neovim as Neovim
import qs.styles.nes.widgets as Nes
import qs.styles.oasis.widgets as Oasis
import qs.styles.ps1.widgets as Ps1
import qs.styles.ps2.widgets as Ps2
import qs.styles.snes.widgets as Snes
import qs.features.bar
import qs.features.windows
import "../../../core/SpecialWorkspaces.js" as Special
import "../../../styles/ff7/widgets/Materia.js" as Materia
import "../../../styles/nes/widgets/Slimes.js" as Slimes

Item {
    id: root

    property string screen_name: ""
    property bool compact: false
    property int bar_height: 30
    // Set by Bar.qml on a left or right bar: the pills stack as a column. The arts below marked `!root.vertical` have no upright drawing and fall back to it.
    property bool vertical: false
    // Set by Bar.qml: the edge of the bar this sits on, which keys the buffer line's fills in LualineState. Empty until then.
    property string bar_edge: ""

    // Final Fantasy Tactics map: an isometric tile per workspace, stretching so every app stands on it.
    readonly property bool slots: !root.vertical && root.drawn_art === "slots"
    // Super Mario World overworld: level dots on a dotted trail, app icons above them.
    readonly property bool map: !root.vertical && root.drawn_art === "map"
    // Pokemon party: a Poke Ball per workspace, the shown ones open into a party box under a cursor, the active app hopping.
    readonly property bool party: !root.vertical && root.drawn_art === "party"
    // Oasis night sky: a star per workspace on a low constellation, apps under their star.
    readonly property bool stars: !root.vertical && root.drawn_art === "constellation"
    // Dragon Quest slime party: a slime leads each workspace's apps, a crowned king on the focused one.
    readonly property bool slimes: !root.vertical && root.drawn_art === "slimes"
    // Pixel art drops to 1x on a bar too short for the 2x pill, e.g. Neovim's fixed 24px bar borrowing it.
    readonly property bool small_art: compact || (Style.bar_height > 0 && Style.bar_height < 32)
    readonly property int slime_pixel: small_art ? 1 : 2
    // Nes.SlimePill's 2px edge inset and its slime; the icons follow 2px on and keep 2px off the far edge.
    readonly property int slime_lead: Slimes.SIZE * slime_pixel + 2
    // Looks that replace the pills with their own row or column (a WorkspaceLook each), by workspace_art value.
    readonly property var looks: ({
        tubes: tubes_look, lcd: lcd_look, map: map_look, slots: slots_look, cells: cells_look, buffers: buffers_look, constellation: constellation_look, slimes: slimes_look,
        party: party_look, materia: materia_look, ps2: ps2_look, diamonds: diamonds_look, squares: squares_look, doors: doors_look, brackets: brackets_look, capsules: capsules_look,
        keycaps: keycaps_look, folders: folders_look, stacks: stacks_look, slider: slider_look, swell: swell_look, spotlight: spotlight_look, tabs: tabs_look, spines: spines_look,
        iris: iris_look, podium: podium_look, tide: tide_look
    })
    readonly property Component look: root.looks[Style.workspace_art] || null
    readonly property bool look_pending: !!look_loader.item && look_loader.item.stand_in !== undefined
    readonly property bool look_drawn: !!root.look && !root.look_pending
    // The art drawn below, for a value with no look of its own and for one whose look is not built yet.
    readonly property string drawn_art: root.look_drawn ? "" : root.look_pending ? look_loader.item.stand_in : Style.workspace_art
    // Where every plain-pill read comes from: the owning style's pills when a named set is borrowed, a plain round pill in the host's colours when "Pills" is picked over a style whose own look is an art or pill set, else the host itself. Styles with a plain "" look keep their own pills (ring, squares) under "". Style.styles holds each style in the current palette, typed like the Style exports.
    readonly property var pill_tokens: {
        const art = root.look_drawn ? Style.workspace_art : root.drawn_art;
        const owner = Style.workspace_pill_owners[art];
        if (owner) return owner === Style.name ? Style : Style.resolve(Style.styles[owner]);
        if (art === "" && Style.base_active.workspace_art !== "") return Style.resolve(Object.assign({}, Style.active, Style.plain_pill_shape));
        return Style;
    }
    readonly property int party_gap: 8
    // FF7 weapon slot bar: apps are materia orbs in sockets linked in pairs.
    readonly property bool materia: !root.vertical && root.drawn_art === "materia"
    readonly property int slot_size: compact ? 22 : 24
    // Metroid door hatches: closed doors show their app count, the active one opens onto its apps.
    readonly property bool doors: !root.vertical && root.drawn_art === "doors"
    // Lualine buffers: numbered tabs with their apps, full bar height.
    readonly property bool buffers: !root.vertical && root.drawn_art === "buffers"
    readonly property int icon_size: materia ? (compact ? 10 : 12) : doors ? (compact ? 12 : 14) : party ? (compact ? 14 : 16) : slimes ? (small_art ? 14 : 16) : slots ? (compact ? 15 : 17) : compact ? 16 : 19
    readonly property int pill_height: materia ? slot_size : doors ? (compact ? 26 : 30) : map ? 34 : slots ? (compact ? 26 : 30) : party ? (compact ? 22 : 26) : slimes ? (small_art ? 22 : 30) : root.pill_tokens.bar_pill_height > 0 ? root.pill_tokens.bar_pill_height - (compact ? 4 : 0) : compact ? 20 : 22
    readonly property int tile_face: compact ? 8 : 10
    readonly property int tile_depth: compact ? 2 : 3

    implicitWidth: row.implicitWidth + (materia ? 12 : 0)
    // The buffers draw their own section fill, so a translucent island leaves its colour out from behind them.
    readonly property bool lualine_fill: root.buffers || (root.look_drawn && !!look_loader.item && look_loader.item.lualine_fill)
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

    Item {
        id: trail
        visible: root.map
        x: -8
        y: 24
        width: Math.max(0, row.width - 3)
        height: 2

        Repeater {
            model: root.map ? Math.floor((trail.width + 3) / 5) : 0

            Rectangle {
                required property int index
                x: index * 5
                width: 2
                height: 2
                color: Qt.tint(Theme.bg_core, Qt.alpha(Theme.theme_secondary_strong, 0.75))
            }
        }
    }

    Ff7.WeaponBar {
        visible: root.materia
        y: -2
        width: row.width + 12
        height: row.height + 4
    }

    // Fills the slot's Item; the Repeater's one-entry model supplies workspace_id and slot_radius as required properties.
    component RowDropTarget: WorkspaceDropTarget {
        required property real slot_radius

        anchors.fill: parent
        radius: slot_radius
    }

    // The icon the looks and the constellation repeat per window; each sets its own glyph size.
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
        x: root.materia ? 6 : 0
        spacing: root.materia ? (root.compact ? 10 : 12) : root.doors ? 2 : root.map ? 8 : root.slots || root.party ? 6 : root.pill_tokens.bar_workspace_gap > 0 ? root.pill_tokens.bar_workspace_gap - (root.compact ? 2 : 0) : root.compact ? 6 : 8

        Loader {
            id: look_loader
            active: !!root.look
            visible: root.look_drawn
            sourceComponent: root.look
        }

        Loader {
            active: root.stars
            visible: active
            sourceComponent: Oasis.Constellation {
                host: root
                windows_on: WindowState.windows_on
                workspace_icon: root.row_icon
                workspace_drop_target: root.row_drop_target
                workspaces: root.workspace_list
                compact: root.compact
                bar_height: root.bar_height
            }
        }

        Loader {
            active: root.buffers
            visible: active
            sourceComponent: Neovim.BufferLine {
                host: root
                workspaces: root.workspace_list
                compact: root.compact
                bar_height: root.bar_height
            }
        }

        Repeater {
            model: root.look_drawn || root.stars || root.buffers ? null : pill_keys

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
                // Pill art that draws its own shape; the style's pill geometry and overlays (diamond, square, ring, materia orb) would distort it when borrowed.
                readonly property bool art: root.materia || root.doors || root.party || root.map || root.slots || pill.qblock || pill.ps2 || root.slimes
                readonly property bool diamond: root.pill_tokens.bar_workspace_diamond && is_empty && !pill.art
                readonly property bool map: root.map
                readonly property int glyph: map ? 15 : root.icon_size
                // Mario ? blocks; the focused workspace is the one already hit.
                readonly property bool qblock: root.drawn_art === "qblock"
                readonly property bool ps2: root.drawn_art === "ps2"
                readonly property var toplevels: WindowState.windows_on(modelData)
                readonly property int cursor_gap: root.party && pill.focused ? root.party_gap : 0
                // Room left of the icons for the party cursor or the slime.
                readonly property int icon_lead: root.slimes ? root.slime_lead : pill.cursor_gap
                readonly property bool ball: root.party && (is_empty || !pill.active)
                property bool hop: false
                // Plain pills: the style's own art is drawn by none of the branches above.
                readonly property bool plain: !root.materia && !root.doors && !pill.qblock && !pill.ps2 && !root.slots && !pill.map && !root.party && !root.slimes && !pill.diamond
                readonly property bool dot: pill.plain && pill.is_empty && !pill.active && root.pill_tokens.bar_workspace_dot.a > 0

                // Hovered dots grow and light a core, the only hint they can be clicked.
                readonly property bool dot_hovered: pill_hover.hovered || dot_hover.hovered
                property real dot_size: pill.dot_hovered ? 11 : 7
                Behavior on dot_size {
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                // Vertical pills are as wide as a round pill is tall and grow along the bar with their icons.
                readonly property int along_padding: (pill.active ? 22 : 12) + root.pill_tokens.bar_pill_pad * 2
                height: root.vertical ? (pill.dot ? 11 : is_empty ? root.pill_height : icons.implicitHeight + pill.along_padding) : pill.dot ? 11 : root.pill_height
                width: root.vertical ? (pill.dot ? 11 : root.pill_height) : root.materia ? (is_empty ? root.slot_size : icons.implicitWidth) : root.doors ? (pill.active && !is_empty ? icons.implicitWidth + height - 4 : height) : root.party ? cursor_gap + (pill.ball ? 16 : icons.implicitWidth + 10) : pill.map ? Math.max(22, icons.implicitWidth + 8) : root.slimes ? pill.icon_lead + (is_empty ? 2 : icons.implicitWidth + 4) : root.slots ? (is_empty ? root.tile_face * 2 + 4 : icons.implicitWidth + root.tile_face + 6) : is_empty ? height : icons.implicitWidth + (pill.active ? 22 : 12) + root.pill_tokens.bar_pill_pad * 2
                radius: pill.map || root.party || root.slots || root.slimes ? 0 : (root.pill_tokens.bar_pill_square && !pill.art) || pill.qblock ? 0 : height / 2
                rotation: pill.diamond ? 45 : 0
                scale: pill.diamond ? 0.75 : 1
                antialiasing: pill.diamond || radius > 0
                color: root.materia || root.doors || pill.qblock || pill.ps2 || root.slots || pill.map || root.party || root.slimes ? "transparent" : pill.dot ? "transparent" : pill.special ? pill.mark : pill.focused ? root.pill_tokens.bar_workspace_focused : pill.active ? (Qt.colorEqual(root.pill_tokens.bar_workspace_active, Theme.theme_secondary) ? root.shown_color(root.pill_tokens.bar_workspace_active) : root.pill_tokens.bar_workspace_active) : root.pill_tokens.bar_workspace_idle
                border.width: !pill.art && root.pill_tokens.bar_workspace_ring.a > 0 && !(root.pill_tokens.bar_workspace_diamond && !is_empty && pill.focused) ? 1 : 0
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

                // Console pill art: NES ? blocks and slimes, PS1 Tactics tiles, PS2 save cubes and lit blocks, SNES map dots, Game Boy Poke Balls and party rows.
                Loader {
                    anchors.fill: parent
                    z: pill.map ? 1 : 0

                    Component {
                        id: metroid_door
                        Metroid.DoorHatch {
                            open: pill.active
                            lit: pill.focused
                            empty: pill.is_empty
                            count: pill.toplevels.length
                            mark: pill.mark
                        }
                    }

                    sourceComponent: root.materia ? ff7_slots : root.doors ? metroid_door : pill.qblock ? nes_qblock : root.slimes ? nes_slime : root.slots ? ps1_card : pill.ps2 ? (pill.is_empty ? ps2_cube : ps2_block) : pill.map ? snes_dot : root.party ? gb_party : null

                    Component {
                        id: ff7_slots
                        Ff7.MateriaLinks {
                            count: pill.toplevels.length
                            slot: root.slot_size
                            mark: pill.mark
                            spacing: icons.spacing
                            lit: pill.focused
                            raised: pill.active || pill_hover.hovered
                        }
                    }

                    Component {
                        id: gb_party
                        Item {
                            Gameboy.PartyCursor {
                                visible: pill.focused
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Gameboy.PokeBall {
                                id: ball
                                visible: pill.ball
                                x: pill.cursor_gap + 1
                                anchors.verticalCenter: parent.verticalCenter
                                full: !pill.is_empty
                                lit: pill.focused
                                mark: pill.mark

                                SequentialAnimation on rotation {
                                    running: ball.visible && pill.attention && PowerSource.on_ac && !!root.Window.window && root.Window.window.visible
                                    loops: Animation.Infinite
                                    alwaysRunToEnd: true
                                    NumberAnimation { to: -18; duration: 90 }
                                    NumberAnimation { to: 18; duration: 180 }
                                    NumberAnimation { to: 0; duration: 90 }
                                    PauseAnimation { duration: 500 }
                                }
                            }

                            Gameboy.PartyBox {
                                visible: !pill.ball
                                x: pill.cursor_gap
                                width: parent.width - pill.cursor_gap
                                height: parent.height
                                selected: pill.focused
                                mark: pill.mark
                            }
                        }
                    }

                    Component {
                        id: snes_dot
                        Item {
                            Snes.MapDot {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 18
                                selected: pill.focused
                                shown: pill.active
                                mark: pill.mark
                                empty: pill.is_empty
                            }
                        }
                    }

                    Component {
                        id: ps1_card
                        Item {
                            Ps1.TacticsTile {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                face: root.tile_face
                                depth: root.tile_depth
                                selected: pill.focused
                                empty: pill.is_empty
                                hovered: !pill.active && pill_hover.hovered
                                mark: pill.mark
                                seams: {
                                    const out = [];
                                    for (let i = 1; i < pill.toplevels.length; i++)
                                        out.push(icons.x + i * (pill.glyph + icons.spacing) - icons.spacing / 2);
                                    return out;
                                }
                            }
                        }
                    }

                    Component {
                        id: nes_qblock
                        Nes.QBlock {
                            kind: pill.focused ? "hit" : "q"
                            show_mark: pill.is_empty
                            tone: pill.mark
                        }
                    }

                    Component {
                        id: nes_slime
                        Nes.SlimePill {
                            pixel: root.slime_pixel
                            empty: pill.is_empty
                            active: pill.active
                            focused: pill.focused
                            mark: pill.mark
                        }
                    }

                    Component {
                        id: ps2_cube
                        Item {
                            Ps2.SaveCube {
                                anchors.centerIn: parent
                                width: Math.round(pill.height * 0.72)
                                color: pill.focused ? Theme.theme_primary_light : Theme.theme_primary
                                selected: pill.focused
                                opacity: pill.focused || pill.active ? 1 : 0.6
                            }
                        }
                    }

                    Component {
                        id: ps2_block
                        Ps2.Block {
                            radius: pill.height / 2
                            selected: pill.focused
                            mark: pill.mark
                            opacity: pill.focused || pill.active || pill.special ? 1 : 0.7
                        }
                    }
                }

                Rectangle {
                    visible: pill.plain && pill.focused && !pill.special && root.pill_tokens.bar_workspace_shade.a > 0
                    anchors.fill: parent
                    radius: pill.radius
                    gradient: Gradient {
                        GradientStop { position: 0; color: root.pill_tokens.bar_workspace_shade }
                        GradientStop { position: 1; color: root.pill_tokens.bar_workspace_focused }
                    }
                }

                Sheen {
                    color_top: pill.plain && !pill.dot ? root.pill_tokens.sheen : "transparent"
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

                MateriaOrb {
                    visible: pill.focused && root.pill_tokens.materia.workspace !== undefined && !pill.art
                    anchors.fill: parent
                    radius: pill.radius
                    glow: false
                    color: !visible ? "transparent" : pill.special ? pill.mark : root.pill_tokens.materia.workspace
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: pill.cursor_gap
                    radius: parent.radius
                    color: root.party ? Style.pixel_shades[3] : Theme.fg_core
                    opacity: !root.slots && !root.materia && !pill.dot && !pill.active && pill_hover.hovered ? 0.1 : 0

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

                Timer {
                    running: root.party && pill.focused && !pill.ball && PowerSource.on_ac
                    interval: 500
                    repeat: true
                    onTriggered: pill.hop = !pill.hop
                    onRunningChanged: if (!running) pill.hop = false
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
                    visible: (!root.doors || pill.active) && !pill.ball
                    anchors.centerIn: pill.map || root.slots ? undefined : parent
                    anchors.horizontalCenter: pill.map || root.slots ? parent.horizontalCenter : undefined
                    anchors.top: pill.map || root.slots ? parent.top : undefined
                    anchors.topMargin: root.slots ? pill.height - root.tile_depth - root.tile_face / 2 + 1 - pill.glyph : 2
                    anchors.horizontalCenterOffset: pill.icon_lead / 2
                    // Level with the slime's eyes, which sit low in the pill above its underline.
                    anchors.verticalCenterOffset: root.slimes ? 2 : 0
                    spacing: root.materia ? 6 : pill.map ? 1 : 2

                    Repeater {
                        // Addresses, so an icon outlives any other window's change.
                        model: ScriptModel {
                            values: pill.toplevels.map(toplevel => toplevel.address)
                        }

                        WorkspaceIcon {
                            id: icon_item
                            required property int index

                            host: root
                            workspace_id: pill.modelData.id
                            glyph: pill.glyph
                            icon_opacity: (pill.map || pill.special) && !pill.focused ? 0.6 : 1
                            width: root.materia ? root.slot_size : pill.glyph + (root.doors || root.slots || pill.map || root.party || root.slimes ? 0 : 4)
                            height: width
                            transform: Translate { y: pill.hop && Hyprland.activeToplevel === icon_item.toplevel ? -2 : 0 }

                            Ff7.MateriaSlot {
                                visible: root.materia
                                anchors.fill: parent
                                lit: pill.focused
                                mark: pill.mark
                                raised: pill.active || pill_hover.hovered
                                color: visible ? Style.materia_palette.days[Materia.slot_names(pill.toplevels.map(t => root.class_of(t)))[icon_item.index]] || "transparent" : "transparent"
                            }
                        }
                    }
                }
            }
        }
    }
}
