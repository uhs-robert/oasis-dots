import QtQuick
import qs.core
import "Retained.js" as Retained
import "Switching.js" as Switching

// Base of a style's animated look: a SwitchingLook whose workspaces and windows stay until they have animated out. Its
// delegate is an AnimatedCell holding an AnimatedIcons run. How to write one: "Adding an animated look" in ../README.md.
SwitchingLook {
    id: root

    // How long a workspace takes to appear or go, a window's icon to do so, and its room in the run to open or close.
    property int cell_ms: 300
    property int icon_ms: 240
    property int room_ms: 160
    property int room_easing: Easing.OutCubic
    // Snaps an icon's room to whole steps of this many pixels, for pixel styles. 0 leaves it smooth.
    property int room_step: 0
    // How far a closing icon's `present` has run down when its room starts to close.
    property real room_hold: 0.4
    // How long a cell's `gained` and `lost` take, and its `lit` each way.
    property int gain_ms: 200
    property int loss_ms: 200
    property int lit_ms: root.gain_ms
    property int unlit_ms: root.loss_ms

    // How long a closed window takes to go, its room included.
    readonly property int icon_out_ms: Math.ceil(Math.max(root.icon_ms, root.icon_ms * (1 - root.room_hold) + root.room_ms))
    // More than a frame, since a deadline can fall just before the last one of the animation it waits for.
    readonly property int leave_margin_ms: 50
    // Long enough for a cell that goes too, which then has its icons to the end. The cell outlasts them, or it would cut
    // them off.
    readonly property int icon_leave_ms: Math.max(root.cell_ms, root.icon_out_ms) + root.leave_margin_ms
    readonly property int cell_leave_ms: root.icon_leave_ms + root.leave_margin_ms

    // These looks move on battery too, unlike the other SwitchingLooks: each motion is short and follows something the
    // user did. Only a loop needs AC.
    live: root.on_screen && held.live
    readonly property bool loops_live: root.on_screen && PowerSource.on_ac

    // `pos` and `open` cost a run per switch, so a look that draws from them asks for it.
    switch_ms: 0
    cell_model: cell_keys_model
    cell_keys: held.entries.map(entry => entry.key)

    // The cell with the focus, null while another monitor has it.
    property Item focused_cell: null
    // For art that travels to the focused cell. Sent just before `focused_cell` changes, so where that art is now can
    // still be read. `from` is null when the focus comes from another monitor.
    signal focus_moved(Item from, Item to)

    // `value` held between 0 and 1, which cuts a stage out of a progress value.
    function unit(value) {
        return Switching.clamp(value, 0, 1);
    }

    function out_cubic(t) {
        return 1 - Math.pow(1 - t, 3);
    }

    // A point given along and across the bar. `place` turns a rectangle.
    function point(along, across) {
        return root.vertical ? Qt.point(across, along) : Qt.point(along, across);
    }

    function is_leaving(key) {
        return held.is_leaving(key);
    }

    function cell_of(key) {
        for (let i = 0; i < root.cell_count; i++) {
            const cell = root.cell_at(i);
            if (cell && cell.ws_key === key) return cell;
        }
        return null;
    }

    function follow_focus() {
        // Nothing is on screen for a moment in the middle of some switches.
        if (!root.marked) return;
        const next = root.marked_focused ? root.cell_of(root.marked_key) : null;
        // A new workspace has the focus before it has its cell, whose arrival calls this again.
        if (root.marked_focused && !next) return;
        if (next === root.focused_cell) return;
        if (next) root.focus_moved(root.focused_cell, next);
        root.focused_cell = next;
    }

    onMarkedChanged: focus_settle.restart()
    onMarked_focusedChanged: focus_settle.restart()
    onRevisionChanged: focus_settle.restart()

    Timer {
        id: focus_settle
        interval: 0
        onTriggered: root.follow_focus()
    }

    // Not the retained list's own model: a ScriptModel names its role `modelData`, which a WorkspaceCell has for the
    // workspace itself.
    KeyedModel {
        id: cell_keys_model
    }

    RetainedKeys {
        id: held
        keys: root.workspaces.map(root.host.key_of)
        leave_ms: root.on_screen ? root.cell_leave_ms : 0
        order: Retained.workspace_order
        onEntriesChanged: cell_keys_model.sync(held.entries.map(entry => entry.key))
    }
}
