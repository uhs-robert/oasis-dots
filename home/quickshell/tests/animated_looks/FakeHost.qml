import QtQuick
import qs.features.bar.looks
import qs.features.windows

// The part of the Workspaces module that looks read, over a plain list: { key, windows: [address], focused, active,
// attention }.
Item {
    id: root

    property var list: []
    // What the clicks asked for.
    property var clicks: []
    property bool vertical: false
    readonly property bool compact: false
    readonly property int bar_height: 34
    readonly property string bar_edge: "top"
    readonly property var pill_tokens: null
    readonly property var workspace_list: root.list
    readonly property alias workspace_keys: key_model

    function put(list) {
        WindowState.toplevels = [].concat(...list.map(ws => ws.windows)).map(address => ({ address: address, title: address }));
        root.list = list;
    }

    onListChanged: key_model.sync(root.list.map(root.key_of))

    KeyedModel {
        id: key_model
    }

    function key_of(ws) { return ws.key; }
    function entry_of(key) { return root.list.find(ws => ws.key === key) || { key: key, id: -1, windows: [] }; }
    function windows_on(ws) { return ws.windows.map(address => WindowState.find(address)).filter(t => t); }
    function is_focused(ws) { return !!ws.focused; }
    function is_active(ws) { return !!ws.focused || !!ws.active; }
    function is_attention(ws) { return !!ws.attention; }
    function mark_color(ws) { return ws.key.startsWith("special:") ? Qt.rgba(1, 1, 0, 1) : Qt.rgba(0, 0, 0, 0); }
    function label_of(ws) { return ws.key; }
    function open_workspace(ws) { root.clicks.push("open " + ws.key); }
    function focus_toplevel(workspace_id, address) { root.clicks.push("focus " + address); }
    function name_of(toplevel) { return toplevel.title; }

    readonly property Component row_icon: Component {
        WorkspaceIcon {
            required property int index
            host: root
        }
    }

    readonly property Component row_drop_target: Component {
        Item {
            required property int workspace_id
            required property real slot_radius
        }
    }
}
