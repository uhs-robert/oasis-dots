import QtQuick
import QtQuick.Effects
import qs.theme

// Modern's capsules, with one idea: the focused one is a surface that lifts off the bar and settles. One curve, and a
// dot and a capsule are one shape, so an empty workspace grows into a capsule without a jump.
AnimatedLook {
    id: root

    readonly property int pill: Math.min(root.compact ? 22 : 26, root.bar_height - 6)
    readonly property int dot: 7
    readonly property int dot_room: 11
    readonly property int spacing: (root.pill_tokens.bar_workspace_gap || 10) - (root.compact ? 2 : 0)
    readonly property int move_ms: 220
    readonly property color alarm: Theme.theme_label
    readonly property color active_fill: Qt.colorEqual(root.pill_tokens.bar_workspace_active, Theme.theme_secondary) ? root.host.shown_color(root.pill_tokens.bar_workspace_active) : root.pill_tokens.bar_workspace_active

    function ease(value) {
        return 1 - Math.pow(1 - Math.max(0, Math.min(1, value)), 3);
    }

    thick: root.vertical ? root.column_width : root.row_height
    // Half of each gap belongs to the cell on either side, so a new cell grows from nothing; the ends give theirs back.
    pad: -Math.floor(root.spacing / 2)
    glyph: root.compact ? 16 : 19
    icon_gap: 6
    cell_ms: 280
    // A closing icon fades for 160 ms before its room starts to close.
    icon_ms: 220
    room_ms: 220
    room_hold: 1 - 160 / 220

    delegate: AnimatedCell {
        id: cell

        readonly property bool is_dot: cell.empty && !cell.focused && !cell.shown
        readonly property real grown: root.ease(cell.present)
        // 0 a dot, 1 a capsule.
        readonly property real full: capsule.value
        readonly property real capsule_len: Math.max(root.pill, icons.length + 14 + 8 * wide.value)
        readonly property real dot_len: root.dot + 4 * hover.value
        readonly property real len: cell.dot_len + (cell.capsule_len - cell.dot_len) * cell.full
        readonly property real girth: cell.dot_len + (root.pill - cell.dot_len) * cell.full
        readonly property real slot: Math.max(root.dot_room, cell.len)
        readonly property real settle: 0.94 + 0.06 * settling.value
        property real breath: 1

        look: root
        extent: (cell.slot + root.spacing) * cell.grown
        body: root.place((cell.extent - cell.len) / 2, (root.thick - cell.girth) / 2, cell.len, cell.girth)
        // The final value: each change rebuilds the drop target.
        body_radius: (cell.is_dot ? root.dot : root.pill) / 2

        onFocusedChanged: {
            wide.run(cell.focused ? 1 : 0, root.move_ms);
            if (cell.focused) {
                // Lit in the first frame: the lift starts halfway.
                lift.value = Math.max(lift.value, 0.55);
                settling.replay(root.move_ms);
            }
            lift.run(cell.focused ? 1 : 0, root.move_ms / Math.max(0.01, Math.abs((cell.focused ? 1 : 0) - lift.value)));
        }
        onIs_dotChanged: capsule.run(cell.is_dot ? 0 : 1, root.move_ms)
        onHoveredChanged: hover.run(cell.hovered && !cell.focused ? 1 : 0, 140)
        Component.onCompleted: {
            lift.value = cell.focused ? 1 : 0;
            wide.value = cell.focused ? 1 : 0;
            // The base has just set `empty`, whose handler has a run under way.
            capsule.stop();
            capsule.value = cell.is_dot ? 0 : 1;
            hover.value = 0;
        }

        Progress {
            id: lift
            live: root.live
            easing.type: Easing.OutCubic
        }

        Progress {
            id: wide
            live: root.live
            easing.type: Easing.OutCubic
        }

        Progress {
            id: capsule
            live: root.live
            easing.type: Easing.OutCubic
        }

        Progress {
            id: settling
            live: root.live
            easing.type: Easing.OutCubic
        }

        Progress {
            id: hover
            live: root.live
            easing.type: Easing.OutCubic
        }

        // The alert ring breathes while the mark lasts.
        Loader {
            active: cell.alert_live
            onActiveChanged: if (!active) cell.breath = 1
            sourceComponent: Item {
                SequentialAnimation {
                    running: true
                    loops: Animation.Infinite
                    NumberAnimation { target: cell; property: "breath"; to: 0.3; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { target: cell; property: "breath"; to: 1; duration: 900; easing.type: Easing.InOutSine }
                }
            }
        }

        Item {
            id: shape
            readonly property real round: Math.min(shape.width, shape.height) / 2
            x: cell.body.x
            y: cell.body.y
            width: cell.body.width
            height: cell.body.height
            scale: cell.settle * (0.6 + 0.4 * cell.grown)
            opacity: cell.grown

            RectangularShadow {
                anchors.fill: parent
                visible: lift.value > 0.01
                radius: shape.round
                offset.y: 1 + 2 * lift.value
                blur: 4 + 8 * lift.value
                color: Qt.alpha(Theme.bg_shadow, 0.6 * lift.value)
            }

            Rectangle {
                anchors.fill: parent
                radius: shape.round
                color: cell.tone({ mark: cell.mark, shown: root.active_fill, rest: Qt.tint(root.pill_tokens.bar_workspace_dot, Qt.alpha(root.pill_tokens.bar_workspace_idle, cell.full)) })
            }

            Rectangle {
                anchors.fill: parent
                radius: shape.round
                opacity: lift.value
                visible: opacity > 0 && !cell.special
                gradient: Gradient {
                    GradientStop { position: 0; color: root.pill_tokens.bar_workspace_shade.a > 0 ? root.pill_tokens.bar_workspace_shade : root.pill_tokens.bar_workspace_focused }
                    GradientStop { position: 1; color: root.pill_tokens.bar_workspace_focused }
                }
            }

            // The light catching the top edge of a lifted surface.
            Rectangle {
                x: shape.round
                y: 1
                width: Math.max(0, shape.width - 2 * shape.round)
                height: 1
                opacity: lift.value * 0.5
                color: Theme.fg_strong
            }

            Rectangle {
                anchors.fill: parent
                radius: shape.round
                visible: cell.hovered && !cell.focused && !cell.is_dot
                color: Qt.alpha(Theme.fg_core, 0.1)
            }

            // A hovered dot grows and lights a core, the only hint that it can be clicked.
            Rectangle {
                anchors.centerIn: parent
                width: 5
                height: 5
                radius: 2.5
                visible: cell.is_dot && opacity > 0
                opacity: hover.value
                color: root.pill_tokens.bar_workspace_focused
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -3
                radius: shape.round + 3
                visible: cell.attention
                color: "transparent"
                border.width: 1.5
                border.color: Qt.alpha(root.alarm, 0.9 * cell.breath)
            }
        }

        AnimatedIcons {
            id: icons
            readonly property rect spot: root.place((cell.extent - icons.length) / 2, (root.thick - root.glyph) / 2, icons.length, root.glyph)
            cell: cell
            x: Math.round(icons.spot.x)
            y: Math.round(icons.spot.y)
            opacity: cell.grown
            scale: cell.settle
            more_room: root.vertical ? 13 : 18
            more.color: Style.text_dim
            more.font.weight: Font.Medium

            delegate: AnimatedIcon {
                id: app
                run: icons

                readonly property real drawn: root.ease(app.leaving ? (app.present - root.room_hold) / (1 - root.room_hold) : Math.min(app.present, app.room * 1.6 - 0.6))

                art.opacity: cell.leaving ? 1 : app.drawn
                art.scale: cell.leaving ? 1 : 0.8 + 0.2 * app.drawn
            }
        }
    }
}
