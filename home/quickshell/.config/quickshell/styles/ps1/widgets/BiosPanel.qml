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
    // The theme's greys are too faint on the blue shading, so text on a card takes these. The amounts keep the muted
    // one near 4:1 on the palette with the least contrast.
    readonly property color muted_ink: root.blue ? Qt.tint(Theme.fg_dim, Qt.alpha(Theme.fg_core, 0.8)) : Style.text_muted
    readonly property color dim_ink: root.blue ? Qt.tint(Theme.fg_dim, Qt.alpha(Theme.fg_core, 0.92)) : Style.text_dim

    // A style borrowing a PS1 view may leave its frames unbordered, and a flat card is only its outline.
    readonly property color rim: Style.frame_border_color.a > 0 ? Style.frame_border_color : Qt.alpha(Theme.blue, 0.55)

    radius: 6
    color: Qt.alpha(Theme.bg_shadow, 0.35)
    border.width: 2
    border.color: root.edge.a > 0 ? root.edge : root.lit ? Theme.theme_primary_light : root.under_pointer ? Qt.alpha(Theme.theme_primary_light, 0.7) : root.rim
    gradient: root.blue ? shading : null

    HoverHandler {
        id: pointer
        enabled: root.hoverable
    }

    // Kept dim so that text stays readable on it.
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
