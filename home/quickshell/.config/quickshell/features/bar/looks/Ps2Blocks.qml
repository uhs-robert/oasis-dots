import QtQuick
import qs.theme
import "Switching.js" as Switching

// The PS2 browser: a save cube per empty workspace, a glass block per occupied one. The focused block floats up a
// little while a highlight crosses its glass and its halo blooms; an empty cube makes a quarter turn.
AnimatedLook {
    id: root

    readonly property bool tight: root.compact || root.row_height < 30
    readonly property int pill: root.tight ? 20 : 22
    readonly property int between: 8
    readonly property color alarm: Theme.theme_label

    function unit(value) {
        return Switching.clamp(value, 0, 1);
    }

    function out_cubic(t) {
        return 1 - Math.pow(1 - t, 3);
    }

    thick: root.pill
    glyph: root.tight ? 16 : 19
    icon_gap: 4
    cell_ms: 380
    icon_ms: 400
    room_ms: 240
    room_easing: Easing.InOutCubic
    // The icon is gone by 0.6, and its room closes soon after.
    room_hold: 0.45
    gain_ms: 200
    lit_ms: 200
    unlit_ms: 280

    delegate: AnimatedCell {
        id: cell

        // Eased out both ways.
        readonly property real glow_in: cell.focused ? root.out_cubic(cell.lit) : cell.lit * cell.lit * cell.lit
        // 0 a cube, 1 a block.
        readonly property real filled: Switching.ease(fill_progress.value)
        readonly property real length: Switching.mix(root.pill, icons.length + 12 + 10 * cell.glow_in, cell.filled)
        readonly property real eased: root.out_cubic(cell.present)
        readonly property color hue: cell.attention ? root.alarm : cell.special ? cell.mark : Theme.theme_primary
        // The bloom, the sweep and the cube's turn, which play once as the focus comes.
        readonly property real since: pick_progress.value * 430
        readonly property real bloom: cell.since >= 430 ? 0 : cell.since < 130 ? 0.3 + 0.7 * (1 - Math.pow(1 - cell.since / 130, 2)) : 0.5 + 0.5 * Math.cos(Math.PI * (cell.since - 130) / 300)
        readonly property real sweep: root.unit(cell.since / 420)
        // How much of the halo's and the glass's focus strength it has.
        readonly property real shine: cell.focused ? Math.max(0.6, cell.glow_in) : cell.glow_in

        look: root
        extent: Math.round((cell.length + root.between) * cell.eased)
        body: root.place(root.between / 2, 0, cell.length, root.pill)
        body_radius: root.pill / 2

        onEmptyChanged: fill_progress.run(cell.empty ? 0 : 1, 240)
        onFocusedChanged: {
            if (cell.focused) pick_progress.replay(430);
            else pick_progress.land();
        }
        // The base has set `empty` by now, which started a run from a block that would override the value.
        Component.onCompleted: {
            fill_progress.stop();
            fill_progress.value = cell.count === 0 ? 0 : 1;
        }

        Progress { id: fill_progress; live: root.live }
        Progress { id: pick_progress; live: root.live }

        Item {
            id: block

            readonly property real seat: root.vertical ? (cell.height - cell.length) / 2 : 0

            x: root.vertical ? 0 : (cell.width - cell.length) / 2
            y: block.seat - Math.round(2 * cell.glow_in)
            width: root.vertical ? root.pill : cell.length
            height: root.vertical ? cell.length : root.pill
            // A workspace that appears or goes shrinks with its room, so it never reaches over a neighbour.
            scale: cell.eased
            opacity: cell.eased

            // Rings leave the block while the mark lasts, on AC power only.
            Loader {
                anchors.fill: parent
                active: cell.alert_live
                sourceComponent: Item {
                    Repeater {
                        model: 2

                        Rectangle {
                            id: ring
                            required property int index
                            property real out
                            anchors.fill: parent
                            anchors.margins: -7 * ring.out
                            visible: ring.out > 0
                            radius: root.pill / 2 + 7 * ring.out
                            color: "transparent"
                            border.width: 1.5
                            border.color: Qt.alpha(root.alarm, 0.75 * (1 - ring.out))

                            SequentialAnimation on out {
                                loops: Animation.Infinite
                                PauseAnimation { duration: ring.index * 650 }
                                NumberAnimation { from: 0; to: 1; duration: 1300; easing.type: Easing.OutCubic }
                                PauseAnimation { duration: (1 - ring.index) * 650 }
                            }
                        }
                    }
                }
            }

            // The glass block.
            Item {
                anchors.fill: parent
                visible: cell.filled > 0
                opacity: cell.filled * (0.7 + 0.3 * (cell.attention || cell.special || cell.shown ? 1 : cell.glow_in))

                Rectangle {
                    x: 2
                    y: 3 + Math.round(2 * cell.glow_in)
                    width: parent.width
                    height: parent.height
                    radius: root.pill / 2
                    color: Qt.alpha(Theme.bg_shadow, 0.35)
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -3 - 3 * cell.bloom
                    radius: root.pill / 2 + 3 + 3 * cell.bloom
                    color: Qt.alpha(cell.hue, cell.attention ? 0.22 : (0.16 + 0.2 * cell.bloom) * cell.shine)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.pill / 2
                    border.width: 1
                    border.color: cell.attention ? Qt.alpha(root.alarm, 0.8) : cell.special ? Qt.alpha(cell.mark, cell.focused ? 0.8 : 0.5) : Qt.alpha(Theme.theme_primary_light, cell.focused ? 0.5 : cell.shown ? 0.35 : 0.16 + 0.34 * cell.glow_in)
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.alpha(cell.hue, cell.focused ? 0.3 : 0.12 + 0.18 * cell.glow_in) }
                        GradientStop { position: 1; color: Qt.alpha(cell.attention || cell.special ? cell.hue : Theme.theme_primary_strong, cell.focused ? 0.16 : 0.05 + 0.11 * cell.glow_in) }
                    }
                }

                // The highlight that crosses the glass once, kept inside its rounded ends.
                Item {
                    anchors.fill: parent
                    anchors.leftMargin: root.vertical ? 1 : 6
                    anchors.rightMargin: anchors.leftMargin
                    anchors.topMargin: root.vertical ? 6 : 1
                    anchors.bottomMargin: anchors.topMargin
                    clip: true
                    visible: cell.sweep < 1

                    Rectangle {
                        readonly property real at: ((root.vertical ? parent.height : parent.width) + 28) * (cell.sweep < 0.5 ? 2 * cell.sweep * cell.sweep : 1 - 2 * (1 - cell.sweep) * (1 - cell.sweep)) - 28
                        x: root.vertical ? 0 : at
                        y: root.vertical ? at : 0
                        width: root.vertical ? parent.width : 14
                        height: root.vertical ? 14 : parent.height
                        radius: 7
                        opacity: Math.sin(Math.PI * cell.sweep)
                        gradient: Gradient {
                            orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.alpha(Theme.fg_strong, 0.45) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                    }
                }

                Rectangle {
                    x: root.pill / 2
                    y: 1
                    width: parent.width - root.pill
                    height: 1
                    color: Qt.alpha(Theme.fg_strong, cell.focused ? 0.35 : 0.12)
                }
            }

            // The cube of an empty workspace.
            Item {
                visible: cell.filled < 1
                opacity: 1 - cell.filled
                scale: 1 + 0.12 * cell.glow_in - 0.3 * cell.filled
                anchors.centerIn: parent
                width: root.tight ? 14 : 16
                height: width

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width + 8 + 6 * cell.bloom
                    height: width
                    radius: width / 2
                    color: Qt.alpha(cell.hue, cell.attention ? 0.22 : (0.18 + 0.2 * cell.bloom) * cell.shine)
                }

                Ps2Cube {
                    anchors.fill: parent
                    turn: 90 * Switching.ease(cell.sweep)
                    lit: cell.focused
                    tone: cell.special ? cell.mark : cell.focused ? Theme.theme_primary_light : Theme.theme_primary
                    opacity: cell.shown ? 1 : 0.6 + 0.4 * cell.glow_in
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: root.pill / 2
                color: Theme.fg_core
                opacity: cell.hovered && !cell.active ? 0.1 : 0
            }
        }

        // Beside the block, as in it the icons would sit under the cell's click area and drop highlight.
        Item {
            z: 2
            x: block.x
            y: block.y
            width: block.width
            height: block.height
            scale: block.scale
            opacity: block.opacity

            AnimatedIcons {
                id: icons
                cell: cell
                x: root.vertical ? Math.floor((root.pill - root.glyph) / 2) : Math.round((cell.length - icons.length) / 2)
                y: root.vertical ? Math.round((cell.length - icons.length) / 2) : Math.floor((root.pill - root.glyph) / 2)
                more_room: root.vertical ? 18 : 22
                more.color: Theme.theme_primary_light
                more.font.family: "Exo 2"
                more.font.weight: Font.DemiBold

                delegate: AnimatedIcon {
                    id: app
                    run: icons

                    readonly property real p: app.present
                    // The icon forms in the last half of an opening and is gone in the first part of a closing. Never
                    // more than its room, as one going behind the "+N" would lie over its neighbour.
                    readonly property real formed: Math.min(app.room, app.leaving ? root.unit((app.p - 0.6) / 0.4) : app.arriving ? root.unit((app.p - 0.45) / 0.55) : 1)

                    icon.opacity: app.formed * (cell.focused ? 1 : 0.75)
                    icon.scale: 0.6 + 0.4 * app.formed
                    icon.icon_opacity: cell.special && !cell.focused ? 0.6 : 1

                    // Motes: they gather into an opening window's icon and drift off from a closing one.
                    Repeater {
                        model: app.arriving || app.leaving ? 6 : 0

                        Rectangle {
                            required property int index
                            readonly property real angle: index * 1.047 + 0.4
                            // Gathering runs 1 to 0 over the first 70%; drifting 0 to 1 as the window goes.
                            readonly property real far: app.leaving ? 1 - app.p : 1 - root.unit(app.p / 0.7)
                            readonly property real reach: (app.leaving ? 13 : 15) * far * (0.7 + 0.3 * (index % 3) / 2)
                            x: root.glyph / 2 + Math.cos(angle + far * 0.9) * reach - 1
                            y: root.glyph / 2 + Math.sin(angle + far * 0.9) * reach * 0.75 - 1 - (app.leaving ? 4 * far : 0)
                            width: 3
                            height: 3
                            radius: 1.5
                            color: Theme.fg_strong
                            opacity: 0.9 * Math.sin(Math.PI * root.unit(app.leaving ? far * 1.05 : 0.15 + far * 0.85))
                        }
                    }
                }
            }
        }
    }
}
