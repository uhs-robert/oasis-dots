import QtQuick

// One workspace of a WorkspaceLook: its state, click, hover, drop target and app icons. The look sizes it, draws
// its art as children and places `icons`; the z values keep the drop highlight and the icons above that art.
Item {
    id: root

    required property Item look
    required property var modelData
    property real glyph: 15

    readonly property var toplevels: root.look.host.windows_on(root.modelData)
    readonly property int count: root.toplevels.length
    // Computed rather than read off `icons`, so a look's sizes are right before the positioner has run.
    readonly property real icons_length: root.count ? root.count * root.glyph + (root.count - 1) * icons_grid.spacing : 0
    readonly property bool focused: root.look.host.is_focused(root.modelData)
    readonly property bool active: root.look.host.is_active(root.modelData)
    readonly property bool attention: root.look.host.is_attention(root.modelData)
    readonly property color mark: root.look.host.mark_color(root.modelData)
    readonly property bool special: root.mark.a > 0
    readonly property string label: root.look.host.label_of(root.modelData)
    readonly property bool hovered: slot_hover.hovered
    property alias icons: icons_grid

    // The icon is a host type this file cannot name, so it is sized and dimmed through an untyped parameter.
    function style_icon(icon) {
        icon.glyph = Qt.binding(() => root.glyph);
        icon.icon_opacity = Qt.binding(() => root.focused || root.active ? 1 : 0.75);
    }

    MouseArea {
        z: 1
        anchors.fill: parent
        onClicked: root.look.host.open_workspace(root.modelData)
    }

    HoverHandler {
        id: slot_hover
    }

    Item {
        z: 1
        anchors.fill: parent

        Repeater {
            model: [{ workspace_id: root.modelData.id, slot_radius: 0 }]
            delegate: root.look.host.row_drop_target
        }
    }

    Grid {
        id: icons_grid
        z: 2
        columns: root.look.vertical ? 1 : -1
        rows: root.look.vertical ? -1 : 1
        spacing: 3

        Repeater {
            model: root.toplevels
            delegate: root.look.host.row_icon
            onItemAdded: (index, item) => root.style_icon(item)
        }
    }
}
