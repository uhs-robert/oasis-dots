import QtQuick
import Quickshell

// A WorkspaceCell whose app icons are a plain row, or column, that the look places as `icons`.
WorkspaceCell {
    id: root

    readonly property int glyph: root.look.glyph
    // Worked out rather than read off `icons`, so a look's sizes are right before the positioner has run.
    readonly property real icons_length: root.count ? root.count * root.glyph + (root.count - 1) * icons_grid.spacing : 0
    property alias icons: icons_grid
    property real icon_opacity: root.focused || root.active ? 1 : 0.75

    // The icon is built from the host's Component, so it is sized and dimmed through an untyped parameter.
    function style_icon(icon) {
        icon.glyph = Qt.binding(() => root.glyph);
        icon.icon_opacity = Qt.binding(() => root.icon_opacity);
    }

    Grid {
        id: icons_grid
        z: 2
        columns: root.look.vertical ? 1 : -1
        rows: root.look.vertical ? -1 : 1
        spacing: root.look.icon_gap

        Repeater {
            model: ScriptModel {
                values: root.addresses
            }
            delegate: root.look.host.row_icon
            onItemAdded: (index, item) => root.style_icon(item)
        }
    }
}
