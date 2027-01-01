import QtQuick

// One workspace of a WorkspaceLook: its state, click, hover and drop target. The look sizes it and draws its art and
// app icons as children; the z values keep the drop highlight above that art and the icons above the highlight.
Item {
    id: root

    required property Item look
    required property var modelData

    readonly property var toplevels: root.look.host.windows_on(root.modelData)
    // What the icons are keyed by: a Repeater over the windows themselves would rebuild every icon on any change.
    readonly property var addresses: root.toplevels.map(toplevel => toplevel.address)
    readonly property int count: root.toplevels.length
    readonly property bool focused: root.look.host.is_focused(root.modelData)
    readonly property bool active: root.look.host.is_active(root.modelData)
    readonly property bool attention: root.look.host.is_attention(root.modelData)
    readonly property color mark: root.look.host.mark_color(root.modelData)
    readonly property bool special: root.mark.a > 0
    readonly property string label: root.look.host.label_of(root.modelData)
    readonly property bool hovered: slot_hover.hovered || edge_hover.hovered
    // From the slot to each edge of the bar, so a pointer pushed against the screen still hits it.
    readonly property real reach: Math.max(0, (root.look.bar_height - (root.look.vertical ? root.width : root.height)) / 2)
    // How far the click and drop areas run into the gap on either side, along the bar.
    property real reach_along: 0
    // What takes and lights under a dragged window, for art that does not fill the reach. Null is all of the reach.
    property var body: null
    property real body_radius: 0

    // On the slot itself, so it still sees the pointer over an icon; the one below covers the reach.
    HoverHandler {
        id: slot_hover
    }

    Item {
        z: 1
        anchors.fill: parent
        anchors.leftMargin: root.look.vertical ? -root.reach : -root.reach_along
        anchors.rightMargin: anchors.leftMargin
        anchors.topMargin: root.look.vertical ? -root.reach_along : -root.reach
        anchors.bottomMargin: anchors.topMargin

        MouseArea {
            anchors.fill: parent
            onClicked: root.look.host.open_workspace(root.modelData)
        }

        HoverHandler {
            id: edge_hover
        }

        Item {
            x: root.body ? root.body.x - parent.x : 0
            y: root.body ? root.body.y - parent.y : 0
            width: root.body ? root.body.width : parent.width
            height: root.body ? root.body.height : parent.height

            Repeater {
                model: [{ workspace_id: root.modelData.id, slot_radius: root.body_radius }]
                delegate: root.look.host.row_drop_target
            }
        }
    }
}
