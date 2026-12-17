import QtQuick
import qs.theme

// One boxed workspace cell for Reticle's bar: an outline that holds the workspace's app icons (the host
// pill draws those and the click, drop and hover handling). The edge and fill say the state:
// focused is ink with an accent tint and a tick left of the box, urgent is the alert colour, hover
// is accent, occupied is ink-40 and empty is ink-22.
Item {
    id: root

    property bool empty: false
    // Shown on its monitor; the focused workspace is also active.
    property bool active: false
    property bool focused: false
    property bool urgent: false
    property bool hovered: false
    // The colour a special workspace wears in place of the state colours; transparent for a normal one.
    property color mark: "transparent"

    // Hover lights only a cell that is not already focused.
    readonly property bool lit: root.hovered && !root.focused

    readonly property color edge_color: root.urgent ? Theme.theme_label : root.mark.a > 0 ? root.mark : root.focused ? Style.bar_workspace_focused : root.lit ? Style.text_accent : root.empty ? Style.hairline_dim : Style.bar_workspace_ring

    Rectangle {
        anchors.fill: parent
        color: root.mark.a > 0 ? Qt.alpha(root.mark, root.focused ? 0.2 : 0.08) : root.active || root.focused ? Style.bar_workspace_active : root.lit ? Style.bar_hover_bg : Style.bar_workspace_idle
        border.width: 1
        border.color: root.edge_color
    }

    // The tick sits outside the box, in the gap before it.
    Rectangle {
        visible: root.focused
        x: -tick_length
        anchors.verticalCenter: parent.verticalCenter
        width: tick_length
        height: 1
        color: root.mark.a > 0 ? root.mark : Style.text_accent

        readonly property int tick_length: 5
    }
}
