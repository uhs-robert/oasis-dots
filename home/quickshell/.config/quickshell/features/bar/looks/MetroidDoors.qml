import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.styles.metroid.widgets as Metroid

// Metroid's door hatches: the focused one opens, and a closed one shows its apps through the shield, a film of energy
// that reacts to an alert and charges up as its workspace appears.
AnimatedLook {
    id: root

    readonly property int door: Math.min(root.small ? 26 : 30, root.thick)
    readonly property int cell_gap: 2
    readonly property color alarm: Theme.theme_label

    // A shield charging up: it catches in steps before it holds.
    function charge(value) {
        return value <= 0 ? 0 : value < 0.2 ? 0.55 : value < 0.35 ? 0.15 : value < 0.55 ? 0.8 : value < 0.7 ? 0.4 : 1;
    }

    glyph: root.small ? 12 : 14
    icon_gap: 2
    cell_ms: 480
    icon_ms: 300
    room_ms: 200

    delegate: AnimatedCell {
        id: cell

        readonly property int door_len: cell.empty ? root.door : Math.round(Math.max(root.door, icons.length + root.door - 4))
        // The frame grows from its middle, the shield charges, then the apps show.
        readonly property real built: root.out_cubic(root.unit(cell.present / 0.45))
        readonly property real charged: root.charge(root.unit((cell.present - 0.4) / 0.4))
        readonly property real apps_in: root.unit((cell.present - 0.65) / 0.35)
        readonly property real open_by: open_progress.value
        readonly property color energy: cell.tone({ attention: root.alarm, mark: cell.mark, rest: Theme.info })
        readonly property bool glowing: cell.focused || cell.attention

        look: root
        raised: cell.active
        extent: Math.round((cell.door_len + root.cell_gap) * cell.built)
        body: root.place(root.cell_gap / 2, Math.round((root.thick - root.door) / 2), cell.door_len, root.door)
        body_radius: root.door / 2

        onRaisedChanged: open_progress.run(cell.raised ? 1 : 0, 220)
        Component.onCompleted: open_progress.value = cell.raised ? 1 : 0

        Progress {
            id: open_progress
            live: root.live
            easing.type: Easing.OutCubic
        }

        Item {
            id: hatch

            readonly property real len: cell.door_len * cell.built
            readonly property real round: Math.min(hatch.width, hatch.height) / 2

            x: cell.body.x + (root.vertical ? 0 : (cell.door_len - hatch.len) / 2)
            y: cell.body.y + (root.vertical ? (cell.door_len - hatch.len) / 2 : 0)
            width: root.vertical ? root.door : hatch.len
            height: root.vertical ? hatch.len : root.door
            visible: hatch.len > 6

            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                radius: hatch.round + 1
                color: "transparent"
                border.width: 1
                border.color: cell.tone({
                    attention: Qt.alpha(root.alarm, 0.45),
                    focused: Qt.alpha(Theme.theme_secondary, 0.35),
                    empty: "transparent",
                    rest: Qt.alpha(cell.energy, 0.25 * (1 - cell.open_by))
                })
            }

            Rectangle {
                anchors.fill: parent
                radius: hatch.round
                color: Theme.bg_crust
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: hatch.round
                color: cell.glowing ? Qt.tint(cell.attention ? root.alarm : cell.special ? cell.mark : Theme.theme_primary_light, Qt.alpha(Theme.fg_dim, 0.3)) : Qt.tint(Theme.bg_surface, Qt.alpha(Theme.fg_dim, cell.empty ? 0.55 : 0.75))
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: hatch.round
                color: Theme.bg_crust
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: hatch.round
                opacity: cell.open_by
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.bg_crust }
                    GradientStop { position: 0.5; color: Qt.tint(Theme.bg_crust, Qt.alpha(Theme.ui_visual_bg, 0.7)) }
                    GradientStop { position: 1; color: Theme.bg_crust }
                }
            }

            // The retracted shield, at the two ends in a row and the two long sides in a column.
            Repeater {
                model: 2

                Item {
                    id: panel
                    required property int index
                    x: panel.index ? hatch.width - 4 - panel.width : 4
                    y: 4
                    width: Math.round((root.door - 8) / 4)
                    height: hatch.height - 8
                    clip: true
                    opacity: cell.open_by
                    visible: panel.opacity > 0

                    Rectangle {
                        x: panel.index ? panel.width - width : 0
                        width: hatch.width - 8
                        height: parent.height
                        radius: hatch.round
                        color: "transparent"
                        border.width: 3
                        border.color: cell.energy
                    }
                }
            }
        }

        AnimatedIcons {
            id: icons
            readonly property rect spot: root.place(root.cell_gap / 2 + Math.round((cell.door_len - icons.length) / 2), Math.round((root.thick - root.glyph) / 2), icons.length, root.glyph)
            cell: cell
            x: spot.x
            y: spot.y
            opacity: cell.apps_in
            more_room: 15
            more.color: Theme.fg_strong

            delegate: AnimatedIcon {
                id: app
                run: icons

                // How far a closing icon has broken up.
                readonly property real shatter: app.leaving ? 1 - root.unit((app.present - root.room_hold) / (1 - root.room_hold)) : 0

                // Only for a window opening on a door that already stands, not for a new door's apps.
                onArrivingChanged: if (app.arriving) scan.replay(520)

                icon.visible: !app.leaving
                art.opacity: root.unit(app.present / 0.5) * root.unit(app.room * 2 - 0.6)

                Progress {
                    id: scan
                    live: root.live
                }

                // The picture tears into bands that slide apart and go out. In an item of their own, since a Repeater
                // stacks its delegates beside itself and warns about each one placed in another parent.
                Item {
                    parent: app

                    Repeater {
                        model: app.leaving ? Math.ceil(root.glyph / 2) : 0

                        Item {
                            id: band
                            required property int index
                            x: (band.index % 2 ? 1 : -1) * Math.round(app.shatter * (3 + band.index % 3 * 2))
                            y: band.index * 2
                            width: root.glyph
                            height: 2
                            clip: true
                            opacity: 1 - app.shatter

                            IconImage {
                                y: -band.y
                                implicitSize: root.glyph
                                source: app.icon.icon_source
                            }
                        }
                    }
                }

                // The visor's scan lock closes on the new icon once and lets go.
                Loader {
                    parent: app
                    x: -3
                    y: -3
                    width: root.glyph + 6
                    height: root.glyph + 6
                    active: scan.value < 1 && !app.leaving && !cell.leaving
                    opacity: scan.value < 0.7 ? 1 : (1 - scan.value) / 0.3
                    sourceComponent: Item {
                        Metroid.ScanLock {
                            arm: 4
                            thickness: 1
                            color: Theme.theme_secondary
                            shown: true
                        }
                    }
                }
            }
        }

        // The shield, over the apps. It thins and draws back as the hatch opens.
        Item {
            id: shield

            readonly property real round: Math.min(shield.width, shield.height) / 2
            readonly property real dense: cell.empty ? 0.35 : 1
            readonly property real strength: (1 - cell.open_by) * cell.charged

            z: 3
            x: hatch.x + 4
            y: hatch.y + 4
            width: hatch.width - 8
            height: hatch.height - 8
            visible: shield.strength > 0.01 && hatch.visible
            opacity: shield.strength
            scale: 1 - 0.3 * cell.open_by

            Rectangle {
                anchors.fill: parent
                radius: shield.round
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Qt.tint(Theme.fg_strong, Qt.alpha(cell.energy, 0.55)), 0.5 * shield.dense) }
                    GradientStop { position: 0.3; color: Qt.alpha(cell.energy, (cell.empty ? 0.5 : 0.4) * shield.dense) }
                    GradientStop { position: 1; color: Qt.alpha(Qt.tint(Theme.bg_core, Qt.alpha(cell.energy, 0.45)), cell.empty ? 0.9 : 0.55) }
                }
                border.width: 1
                border.color: Qt.alpha(cell.energy, 0.7 * shield.dense)
            }

            Rectangle {
                x: shield.round * 0.6
                y: 2
                width: Math.max(2, shield.width - shield.round * 1.2)
                height: 1
                color: Qt.alpha(Theme.fg_strong, 0.35 * shield.dense)
            }

            HoverTint {
                cell: cell
                anchors.fill: parent
                radius: shield.round
            }

            // The light crossing an alerted door: a hairline in a faint glow, so the icon under it stays legible. A
            // wide even band reads as a pale blob on the icon.
            Loader {
                anchors.fill: parent
                active: cell.alert_live && shield.visible
                sourceComponent: Item {
                    id: sweep

                    readonly property real span: (root.vertical ? sweep.height : sweep.width) - shield.round
                    property real travel
                    // From the middle of the shield to the light, and how far the round end lets it reach across.
                    readonly property real at: shield.round / 2 + sweep.travel * sweep.span
                    readonly property real into_end: Math.max(0, shield.round - Math.min(sweep.at, (root.vertical ? sweep.height : sweep.width) - sweep.at))
                    readonly property real reach: 2 * Math.sqrt(Math.max(0, shield.round * shield.round - sweep.into_end * sweep.into_end)) - 2

                    opacity: Math.sin(sweep.travel * Math.PI)

                    // 30 steps a second, about a pixel each: a frame-rate animation repaints twice as often to the same
                    // effect.
                    Timer {
                        running: true
                        interval: 33
                        repeat: true
                        onTriggered: sweep.travel = (sweep.travel + 0.03) % 1
                    }

                    Rectangle {
                        x: root.vertical ? Math.round((sweep.width - width) / 2) : Math.round(sweep.at) - 4
                        y: root.vertical ? Math.round(sweep.at) - 4 : Math.round((sweep.height - height) / 2)
                        width: root.vertical ? sweep.reach : 9
                        height: root.vertical ? 9 : sweep.reach
                        gradient: Gradient {
                            orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.alpha(Theme.fg_strong, 0) }
                            GradientStop { position: 0.5; color: Qt.alpha(Theme.fg_strong, 0.3) }
                            GradientStop { position: 1; color: Qt.alpha(Theme.fg_strong, 0) }
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.vertical ? parent.width : 1
                            height: root.vertical ? 1 : parent.height
                            color: Qt.alpha(Theme.fg_strong, 0.8)
                        }
                    }
                }
            }
        }
    }
}
