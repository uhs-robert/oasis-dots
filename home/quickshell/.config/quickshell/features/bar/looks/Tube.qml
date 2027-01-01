import QtQuick
import qs.core
import qs.theme

// The glass of one picture tube in the TubeBank: switched off with the dot a dying tube leaves at its centre when
// empty, on standby while it holds windows, lit while its workspace is on a screen.
Item {
    id: root

    property bool empty: false
    property bool active: false
    property bool focused: false
    property bool attention: false
    property bool hovered: false
    property color mark: "transparent"

    readonly property color tone: root.attention ? Theme.theme_label : root.mark.a > 0 ? root.mark : root.focused ? Style.bar_workspace_focused : Theme.theme_primary_light
    readonly property bool lit: root.focused || root.active
    // How far the picture has opened: a tube warms up from a line across its middle.
    property real power: root.lit ? 1 : 0

    Behavior on power {
        enabled: PowerSource.on_ac
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }

    // Glow spilling past the bezel.
    Rectangle {
        visible: root.focused || root.attention
        anchors.fill: parent
        anchors.margins: -2
        radius: 7
        color: "transparent"
        border.width: 2
        border.color: Qt.alpha(root.tone, 0.22)
    }

    Rectangle {
        id: glass
        anchors.fill: parent
        radius: 5
        clip: true
        color: Qt.tint(Theme.bg_crust, Qt.alpha(Theme.theme_primary, root.empty ? 0.1 : root.hovered ? 0.34 : 0.22))
        border.width: 1
        border.color: root.focused || root.attention ? root.tone : root.hovered ? Style.bar_fg : Qt.alpha(root.mark.a > 0 ? root.mark : Theme.theme_primary_light, root.empty ? 0.3 : root.active ? 0.9 : 0.5)

        // The picture.
        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 4
            height: Math.max(1, (parent.height - 4) * root.power)
            radius: 3
            visible: root.power > 0.01
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(root.tone, root.focused ? 0.28 : 0.14) }
                GradientStop { position: 0.5; color: Qt.alpha(root.tone, root.focused ? 0.5 : 0.26) }
                GradientStop { position: 1; color: Qt.alpha(root.tone, root.focused ? 0.28 : 0.14) }
            }
        }

        // Scanlines on the glass.
        Column {
            x: 2
            y: 2
            spacing: 2
            visible: !root.empty || root.lit

            Repeater {
                model: Math.max(0, Math.floor((glass.height - 4) / 3))

                Rectangle {
                    width: glass.width - 4
                    height: 1
                    color: Qt.alpha(Theme.bg_shadow, 0.28)
                }
            }
        }

        // The dead tube's dot; hovering stretches it toward the line it powers on from.
        Item {
            visible: root.empty && !root.lit
            anchors.fill: parent

            Rectangle {
                id: dot
                anchors.centerIn: parent
                width: root.hovered ? glass.width - 10 : 2
                height: 2
                color: root.hovered ? Style.bar_fg : Qt.alpha(root.tone, 0.9)

                Behavior on width {
                    enabled: PowerSource.on_ac
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: dot.width + 4
                height: 6
                radius: 3
                color: Qt.alpha(root.tone, 0.18)
            }
        }

        // The curved glass catching the light.
        Rectangle {
            x: 4
            y: 3
            width: Math.min(9, glass.width / 3)
            height: 1
            color: Qt.alpha(Theme.fg_core, root.lit ? 0.45 : 0.22)
        }

        Rectangle {
            x: 3
            y: 4
            width: 1
            height: 4
            color: Qt.alpha(Theme.fg_core, root.lit ? 0.45 : 0.22)
        }

        // Lost vertical hold: a bar rolling down the picture of a tube whose window wants attention. It rests across
        // the middle on battery.
        Rectangle {
            id: roll
            property real travel: 0
            visible: root.attention
            x: 1
            y: roll_animation.running ? -roll.height + roll.travel * (glass.height + roll.height) : (glass.height - roll.height) / 2
            width: glass.width - 2
            height: 4
            color: Qt.alpha(Theme.theme_label, 0.55)

            NumberAnimation on travel {
                id: roll_animation
                running: root.attention && PowerSource.on_ac && !!root.Window.window && root.Window.window.visible
                from: 0
                to: 1
                duration: 1100
                loops: Animation.Infinite
            }
        }
    }
}
