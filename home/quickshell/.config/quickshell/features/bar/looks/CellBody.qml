import QtQuick
import qs.theme

// A workspace's body: a surface tinted toward the primary by `tint`, its edge turning primary with `lit`. Attention is
// the accent edge alone, whatever the other two say.
Rectangle {
    id: root

    property real tint: 0
    property real lit: 0
    property bool attention: false
    property bool hovered: false
    property real idle_edge: 0.8

    color: Qt.tint(Qt.tint(Theme.bg_surface, Qt.alpha(Theme.theme_primary, root.tint)), Qt.alpha(Theme.fg_core, root.hovered ? 0.1 : 0))
    border.width: 1
    border.color: root.attention ? Theme.theme_accent : Qt.tint(Qt.alpha(root.hovered ? Theme.fg_dim : Theme.fg_muted, root.idle_edge), Qt.alpha(Theme.theme_primary, root.lit))
}
