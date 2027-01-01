import QtQuick

// One cell of a SwitchingLook. The look states its `extent` along the bar and draws in it.
WorkspaceCell {
    id: root

    required property string ws_key
    required property int index
    property real extent: 0
    // 1 under the marker, 0 away from it.
    readonly property real near: root.look.near(root.index)
    readonly property real open: root.look.open_of(root.ws_key)
    // `near` for colour: weaker on a monitor that does not have the focus.
    readonly property real glow: root.near * root.look.marker_strength
    readonly property real offset: root.look.layout.offsets[root.index] || 0

    modelData: root.look.host.entry_of(root.ws_key)
    // Above a look's backdrop, which is at 0.
    z: 1
    reach_along: root.look.gap / 2
    x: root.look.vertical ? 0 : root.offset
    y: root.look.vertical ? root.offset : 0
    width: root.look.vertical ? root.look.thick : root.extent
    height: root.look.vertical ? root.extent : root.look.thick
}
