import QtQuick
import qs.theme

// The PS1 card: a flat outlined box. The BIOS menu's blue shading, glossy upper half and light rim mark only the card
// that is picked (`lit`) or under the pointer.
Rectangle {
    id: root

    property bool lit: false
    property bool hovered: false
    // For a card whose owner handles no hover itself. Off for one that only shows something.
    property bool hoverable: false
    // A line color of the caller's own (a danger edge); it replaces every state's rim.
    property color edge: "transparent"
    readonly property bool under_pointer: root.hovered || pointer.hovered
    readonly property bool blue: root.lit || root.under_pointer
    // The muted grey is too faint at the top of the blue shading, so text there takes this instead.
    readonly property color muted_ink: root.blue ? Qt.tint(Theme.fg_dim, Qt.alpha(Theme.fg_core, 0.75)) : Style.text_muted

    radius: 6
    color: Qt.alpha(Theme.bg_shadow, 0.35)
    border.width: 2
    border.color: root.edge.a > 0 ? root.edge : root.lit ? Theme.theme_primary_light : root.under_pointer ? Qt.alpha(Theme.theme_primary_light, 0.7) : Style.frame_border_color
    gradient: root.blue ? shading : null

    HoverHandler {
        id: pointer
        enabled: root.hoverable
    }

    // Kept dim enough for the theme's greys to stay readable on it.
    Gradient {
        id: shading
        GradientStop { position: 0; color: Qt.tint(Theme.bg_surface, Qt.alpha(Theme.blue, root.lit ? 0.26 : 0.2)) }
        GradientStop { position: 1; color: Qt.tint(Theme.bg_crust, Qt.alpha(Theme.blue, root.lit ? 0.14 : 0.11)) }
    }

    Rectangle {
        visible: root.blue
        x: 2
        y: 2
        width: parent.width - 4
        height: (parent.height - 4) / 2
        radius: Math.max(0, parent.radius - 2)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Theme.fg_strong, root.lit ? 0.07 : 0.05) }
            GradientStop { position: 1; color: Qt.alpha(Theme.fg_strong, 0.01) }
        }
    }
}
