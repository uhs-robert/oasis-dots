import QtQuick
import qs.core
import qs.theme
import "Switching.js" as Switching

// A WorkspaceLook with a marker that travels on a switch. It lays a SwitchingCell per workspace along the bar from each
// cell's `extent`, and everything drawn for a switch is a function of `pos`, so a cell rebuilt or a list changed halfway
// through draws the same frame. Children are placed in the track: `thick` px across the bar, `length` along it.
WorkspaceLook {
    id: root

    default property alias art: track.data
    property alias delegate: cells.delegate
    property real gap: 0
    // Room at both ends for art that overhangs the end cells.
    property real pad: 0

    readonly property bool mirrored: root.host.bar_edge === "right"
    readonly property bool small: root.compact || root.bar_height < 30
    property int thick: Math.min(root.small ? 26 : 30, root.vertical ? root.column_width : root.bar_height)
    readonly property int number_size: Math.max(8, Math.min(16, Math.round(Style.bar_font_size * 0.7)))
    // The height a number takes on a line of its own, in a column.
    readonly property int number_line: Math.ceil(root.number_size * 1.2)
    readonly property int dot_size: root.compact ? 5 : 6

    glyph: root.small ? 15 : 18

    property real from_pos: -1
    property int to_index: -1
    property string to_key: ""
    property var listed_keys: []
    property real t: 1
    readonly property real eased: Switching.ease(root.t)
    readonly property real pos: root.to_index < 0 ? -1 : Switching.mix(root.from_pos, root.to_index, root.eased)
    // Sent before the state above takes `next` (Switching.retarget), for a look that keeps positions of its own.
    signal retargeted(var next)

    // The workspace on screen: the focused one, else the one this monitor shows.
    readonly property var marked: root.workspaces.find(w => root.host.is_focused(w)) || root.workspaces.find(w => root.host.is_active(w)) || null
    readonly property string marked_key: root.marked ? root.host.key_of(root.marked) : ""
    readonly property bool marked_focused: !!root.marked && root.host.is_focused(root.marked)
    // The marker is the theme's primary everywhere, and muted on a monitor that does not have the focus.
    readonly property real marker_strength: root.marked_focused ? 1 : 0.45
    readonly property color marker_fill: root.marked_focused ? Theme.theme_primary : Qt.tint(Theme.bg_surface, Qt.alpha(Theme.theme_primary, root.marker_strength))
    readonly property color marker_ink: root.marked_focused ? Theme.bg_core : Theme.fg_strong

    readonly property bool on_screen: root.visible && !!root.Window.window && root.Window.window.visible
    // Whether a switch may animate: on AC and on screen. Otherwise it lands at once, a running one too.
    property bool live: PowerSource.on_ac && root.on_screen
    property int switch_ms: 420

    // The workspaces drawn, as a model with a `ws_key` role and as the same keys in an array.
    property var cell_model: root.host.workspace_keys
    property var cell_keys: root.workspaces.map(root.host.key_of)
    readonly property alias cell_count: cells.count
    // Reads `revision`, as itemAt alone would leave a binding with the cell from before a change.
    function cell_at(index) {
        root.revision;
        return cells.itemAt(index);
    }

    property int revision: 0
    readonly property var layout: {
        root.revision;
        const offsets = [], extents = [], ends = [];
        let next = 0;
        for (let i = 0; i < cells.count; i++) {
            const cell = cells.itemAt(i);
            const extent = cell ? cell.extent : 0;
            offsets.push(next);
            extents.push(extent);
            ends.push(next + extent);
            next += extent + root.gap;
        }
        return { offsets: offsets, extents: extents, ends: ends, length: Math.max(0, next - root.gap) };
    }
    readonly property real length: root.layout.length
    // The moving marker's start and length along the bar.
    readonly property real marker_start: Switching.at(root.layout.offsets, root.pos)
    readonly property real marker_length: Switching.at(root.layout.extents, root.pos)

    // How far each cell is open. Apart from `near`, which every workspace passed over reaches, so that only the ones
    // being left and entered change size and the row's length moves one way.
    property var open_from: ({})
    function open_of(key) {
        return Switching.mix(root.open_from[key] || 0, key === root.to_key ? 1 : 0, root.eased);
    }

    function near(index) {
        return Switching.near(root.pos, index);
    }

    function at(values, p) {
        return Switching.at(values, p);
    }

    function mix(a, b, ratio) {
        return Switching.mix(a, b, ratio);
    }

    // A place across the bar, measured from the top or the screen edge of a left bar, flipped on a right one.
    function across(position, size) {
        return root.vertical && root.mirrored ? root.thick - position - size : position;
    }

    // A rectangle given along and across the bar, in the track's coordinates.
    function place(along, cross, along_size, cross_size) {
        return root.vertical ? Qt.rect(root.across(cross, cross_size), along, cross_size, along_size) : Qt.rect(along, cross, along_size, cross_size);
    }

    // Hidden special workspaces are dimmed in the secondary colour, not the accent tint of the pills: the accent means
    // attention in these looks.
    function special_ink(cell) {
        return cell.focused ? Theme.theme_secondary : Qt.tint(Theme.fg_dim, Qt.alpha(Theme.theme_secondary, 0.5));
    }

    // A number's colour: attention, then special, then shown away from the marker, then occupied or empty.
    function ink(cell, occupied, empty) {
        return cell.attention ? Theme.theme_accent : cell.special ? root.special_ink(cell) : cell.active && cell.near < 0.5 ? Theme.theme_primary : cell.count ? occupied : empty;
    }

    // For a number straight on the bar, and for one on a body of the palette's surface colours.
    function bar_ink(cell) {
        return root.ink(cell, Style.bar_fg, Qt.alpha(Style.bar_fg, 0.55));
    }

    function body_ink(cell) {
        return root.ink(cell, Theme.fg_core, Theme.fg_dim);
    }

    function retarget() {
        // `cell_keys` may take in a new workspace a moment after it is marked, and that change comes back here.
        if (root.marked_key !== "" && root.cell_keys.indexOf(root.marked_key) < 0) return;
        const next = Switching.retarget({ from: root.from_pos, to: root.to_index, key: root.to_key, keys: root.listed_keys, t: root.t }, root.cell_keys, root.marked_key, root.live && root.switch_ms > 0);
        root.retargeted(next);
        if (next.restart || next.t >= 1) switch_run.stop();
        // A switch that interrupts another starts from however far each cell had got.
        if (next.restart) {
            const open = {};
            for (let i = 0; i < cells.count; i++) {
                const cell = cells.itemAt(i);
                if (cell) open[cell.ws_key] = cell.open;
            }
            root.open_from = open;
        }
        root.from_pos = next.from;
        root.to_index = next.to;
        root.to_key = next.key;
        root.listed_keys = next.keys;
        if (next.restart) {
            root.t = 0;
            switch_run.start();
        } else {
            root.t = next.t;
            if (next.t < 1 && !switch_run.running) switch_run.start();
        }
    }

    onCell_keysChanged: settle.restart()
    onMarked_keyChanged: settle.restart()
    Component.onCompleted: root.retarget()
    onLiveChanged: {
        if (root.live) return;
        switch_run.stop();
        root.t = 1;
    }

    implicitWidth: root.vertical ? root.thick : root.length + root.pad * 2
    implicitHeight: root.vertical ? root.length + root.pad * 2 : root.row_height

    // In `data`, since the default property is the track's.
    data: [
        // Deferred so a switch that changes the list too is handled once. A Timer dies with the look, where a
        // Qt.callLater would still run after a change of look had destroyed it.
        Timer {
            id: settle
            interval: 0
            onTriggered: root.retarget()
        },

        NumberAnimation {
            id: switch_run
            target: root
            property: "t"
            from: 0
            to: 1
            duration: root.switch_ms
        },

        Item {
            id: track
            x: root.vertical ? Math.round((root.width - root.thick) / 2) : root.pad
            y: root.vertical ? root.pad : Math.round((root.height - root.thick) / 2)
            width: root.vertical ? root.thick : root.length
            height: root.vertical ? root.length : root.thick

            // Keyed by workspace, so a cell outlives a change elsewhere in the list.
            Repeater {
                id: cells
                model: root.cell_model
                onItemAdded: root.revision++
                onItemRemoved: root.revision++
            }
        }
    ]
}
