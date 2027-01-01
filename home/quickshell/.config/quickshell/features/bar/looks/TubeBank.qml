import QtQuick

// Picture tubes: one small CRT per workspace with its apps on the glass, side by side in a row and stacked in a
// column. Order alone says which is which.
WorkspaceLook {
    id: root

    readonly property int row_tube_height: Math.min(root.compact ? 22 : 24, root.bar_height - 2)
    readonly property int column_tube_width: Math.min(28, root.column_width)
    // An empty tube is a set's landscape face: this wide in a row, this tall in a column.
    readonly property int empty_width: 28
    readonly property int empty_height: root.compact ? 20 : 22
    // From the bezel to the apps, at the ends of the run.
    readonly property int row_padding: 9
    readonly property int column_padding: 6

    glyph: Math.min(root.compact ? 16 : 19, (root.vertical ? root.column_tube_width : root.row_tube_height) - 4)
    icon_gap: root.vertical ? 4 : 6

    implicitWidth: root.vertical ? root.column_tube_width : tubes.implicitWidth + 4
    implicitHeight: root.vertical ? tubes.implicitHeight + 4 : root.row_height

    Grid {
        id: tubes
        anchors.centerIn: parent
        columns: root.vertical ? 1 : -1
        rows: root.vertical ? -1 : 1
        spacing: 5

        // Keyed, so a tube outlives a change to the list and still warms up or cools down.
        Repeater {
            model: root.host.workspace_keys

            WorkspaceSlot {
                id: slot

                required property string ws_key

                look: root
                modelData: root.host.entry_of(slot.ws_key)
                width: root.vertical ? root.column_tube_width : slot.count ? slot.icons_length + 2 * root.row_padding : root.empty_width
                height: !root.vertical ? root.row_tube_height : slot.count ? slot.icons_length + 2 * root.column_padding : root.empty_height
                icon_opacity: slot.focused || (slot.active && !slot.special) ? 1 : slot.special ? 0.6 : 0.8
                icons.x: Math.round((slot.width - (root.vertical ? slot.glyph : slot.icons_length)) / 2)
                icons.y: Math.round((slot.height - (root.vertical ? slot.icons_length : slot.glyph)) / 2)

                Tube {
                    anchors.fill: parent
                    empty: slot.count === 0
                    active: slot.active
                    focused: slot.focused
                    attention: slot.attention
                    hovered: slot.hovered
                    mark: slot.mark
                }
            }
        }
    }
}
