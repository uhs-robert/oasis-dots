pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../../core/AttentionMarks.js" as Marks
import "../../core/SpecialWorkspaces.js" as Special

// The workspaces whose windows rang the terminal bell or sent Hyprland's `urgent` event, until the owner focuses that
// window or workspace, or the window closes. Marks live in memory only: a bar restart starts with none, because the
// events have no query behind them.
//
// The event handler passes event data to the reducer and reads no Hyprland state, so an event during logout reads
// nothing (#1486). What needs the window list happens in bindings: a mark is dropped once its window is focused or on
// a focused workspace, and the workspace of a window is resolved when drawing, so a moved window takes its mark along.
Singleton {
    id: root

    readonly property bool enabled: AttentionSettings.enabled
    property var marks: Marks.initial()

    // { address: workspace_key } of every window Quickshell lists.
    readonly property var workspace_of: Marks.workspace_map(Hyprland.toplevels.values.map(t => ({
        address: t.address,
        workspace: t.workspace ? { id: t.workspace.id, name: t.workspace.name } : null
    })))
    readonly property string focused_monitor: root.marks.focused_monitor || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")
    // Events name the focused workspace; Quickshell's models stand in until the first one.
    readonly property var focus_keys: Marks.focus_keys(root.marks, Special.open_on(SpecialState.by_monitor, root.focused_monitor), Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0 ? String(Hyprland.focusedWorkspace.id) : "")
    readonly property var settled: Marks.settle(root.marks, root.workspace_of, root.focus_keys, WindowState.active_address)
    onSettledChanged: if (root.settled !== root.marks) root.marks = root.settled

    readonly property var marked_keys: root.enabled ? Marks.marked_keys(root.marks, root.workspace_of) : ({})

    // An entry of the workspace list: a workspace object, or one the bar makes up (id and name).
    function is_marked(ws) {
        return root.marked_keys[Marks.workspace_key(ws)] === true;
    }

    onEnabledChanged: if (!root.enabled) root.marks = Marks.cleared(root.marks)

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            // The focus events are followed even while off, so the marks start right when it is turned on.
            if (!root.enabled && (event.name === "bell" || event.name === "urgent")) return;
            root.marks = Marks.follow(root.marks, event.name, event.data);
        }
    }
}
