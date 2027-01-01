import QtQuick
import qs.theme
import "Switching.js" as Switching

// Reticle's boxed cells: an outlined box per workspace holding its apps, edge and fill by state, and one set of corner
// brackets for the whole row, which flies open to the focused box and closes onto it. Outlines and icons are plotted by
// a hairline, never faded.
AnimatedLook {
    id: root

    readonly property int side: Math.min(root.small ? 22 : 26, root.bar_height)
    // Before each box, and part of its cell. The focus tick stands in it.
    readonly property int lead: 8
    readonly property int padding: 6
    readonly property color alarm: Theme.theme_label

    function unit(value) {
        return Switching.clamp(value, 0, 1);
    }

    function mark_or_accent(cell) {
        return cell.special ? cell.mark : Style.text_accent;
    }

    thick: root.side
    glyph: root.small ? 14 : 16
    icon_gap: 6
    cell_ms: 440
    icon_ms: 300
    room_ms: 140

    onFocus_moved: (from, to) => brackets.fly_to(to, from !== null)
    onLiveChanged: if (!root.live) brackets.land()

    delegate: AnimatedCell {
        id: cell

        readonly property real box_length: Math.max(root.side, icons.length + 2 * root.padding)
        // A workspace that appears: its room opens, the outline is traced, then the apps are plotted. Backwards as it goes.
        readonly property real opened: 1 - Math.pow(1 - root.unit(cell.present / 0.3), 3)
        readonly property real traced: root.unit((cell.present - 0.12) / 0.55)
        readonly property real plotted: root.unit((cell.present - 0.6) / 0.4)

        look: root
        extent: Math.round((root.lead + cell.box_length) * cell.opened)
        body: root.place(root.lead, 0, cell.box_length, root.side)

        // Keeps the box inside the room while it opens. Not the cell, whose click area a clip would cut too.
        Item {
            readonly property int overhang: 4
            x: root.vertical ? -overhang : 0
            y: root.vertical ? 0 : -overhang
            width: cell.width + (root.vertical ? 2 * overhang : 0)
            height: cell.height + (root.vertical ? 0 : 2 * overhang)
            clip: cell.present < 1

            Item {
                id: box
                readonly property color edge: cell.tone({ attention: root.alarm, focused: Style.bar_workspace_focused, hovered: Style.text_accent, empty: Style.hairline_dim, rest: Style.bar_workspace_ring })
                // How far round the outline the pen has got, clockwise from the top left corner.
                readonly property real pen: cell.traced * 2 * (box.width + box.height)

                x: cell.body.x - parent.x
                y: cell.body.y - parent.y
                width: cell.body.width
                height: cell.body.height

                Rectangle {
                    anchors.fill: parent
                    visible: cell.traced >= 1
                    color: cell.tone({ mark: Qt.alpha(cell.mark, cell.focused ? 0.2 : 0.08), focused: Style.bar_workspace_active, shown: Style.bar_workspace_active, hovered: Style.bar_hover_bg, rest: Style.bar_workspace_idle })
                }

                Rectangle {
                    color: box.edge
                    width: Switching.clamp(box.pen, 0, box.width)
                    height: 1
                }

                Rectangle {
                    color: box.edge
                    x: box.width - 1
                    width: 1
                    height: Switching.clamp(box.pen - box.width, 0, box.height)
                }

                Rectangle {
                    color: box.edge
                    x: box.width - width
                    y: box.height - 1
                    width: Switching.clamp(box.pen - box.width - box.height, 0, box.width)
                    height: 1
                }

                Rectangle {
                    color: box.edge
                    y: box.height - height
                    width: 1
                    height: Switching.clamp(box.pen - 2 * box.width - box.height, 0, box.height)
                }

                // The focus tick.
                Rectangle {
                    visible: cell.focused
                    x: root.vertical ? Math.floor(box.width / 2) : -5
                    y: root.vertical ? -5 : Math.floor(box.height / 2)
                    width: root.vertical ? 1 : 5
                    height: root.vertical ? 5 : 1
                    color: root.mark_or_accent(cell)
                }

                // A hairline with a short trail sweeps the box while the alert lasts.
                Loader {
                    anchors.fill: parent
                    anchors.margins: 1
                    active: cell.alert_live
                    sourceComponent: Item {
                        id: sweep
                        readonly property int trail: 12
                        property real travel
                        readonly property int head: Math.round(sweep.travel * ((root.vertical ? sweep.height : sweep.width) + sweep.trail))
                        clip: true

                        NumberAnimation on travel {
                            from: 0
                            to: 1
                            duration: 1400
                            loops: Animation.Infinite
                        }

                        Rectangle {
                            x: root.vertical ? 0 : sweep.head - sweep.trail
                            y: root.vertical ? sweep.head - sweep.trail : 0
                            width: root.vertical ? sweep.width : sweep.trail
                            height: root.vertical ? sweep.trail : sweep.height
                            gradient: Gradient {
                                orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                                GradientStop { position: 0; color: Qt.alpha(root.alarm, 0) }
                                GradientStop { position: 1; color: Qt.alpha(root.alarm, 0.4) }
                            }
                        }

                        Rectangle {
                            x: root.vertical ? 0 : sweep.head
                            y: root.vertical ? sweep.head : 0
                            width: root.vertical ? sweep.width : 1
                            height: root.vertical ? 1 : sweep.height
                            color: root.alarm
                        }
                    }
                }

                Rectangle {
                    visible: cell.attention
                    x: box.width - 2
                    y: -2
                    width: 4
                    height: 4
                    color: root.alarm
                }
            }
        }

        AnimatedIcons {
            id: icons
            readonly property rect spot: root.place(root.lead + Math.round((cell.box_length - icons.length) / 2), Math.round((root.side - root.glyph) / 2), icons.length, root.glyph)
            cell: cell
            x: spot.x
            y: spot.y
            more_room: root.vertical ? 11 : Math.max(15, Math.ceil(icons.more.implicitWidth) + 2)
            more_ms: 0
            more.opacity: icons.more_on ? cell.plotted : 0
            more.color: Qt.alpha(Style.bar_fg, 0.75)

            delegate: AnimatedIcon {
                id: app
                run: icons

                // How much of the icon is plotted, from its leading edge. The room is mostly open first, and a closing
                // icon keeps its room until it is wiped.
                readonly property real wipe: Math.min(app.leaving ? root.unit((app.present - root.room_hold) / (1 - root.room_hold)) : root.unit((app.present - 0.3) / 0.7), cell.plotted, root.unit((app.room - 0.5) / 0.5))
                readonly property int cut: Math.round(app.wipe * root.glyph)

                art.clip: app.wipe < 1
                art.width: root.vertical ? root.glyph : app.cut
                art.height: root.vertical ? app.cut : root.glyph
                icon.tint: cell.attention ? root.alarm : "transparent"
                icon.icon_opacity: cell.special && !cell.focused ? 0.6 : 1

                // Outside `art`, which would clip it.
                Rectangle {
                    parent: app
                    visible: app.wipe > 0 && app.wipe < 1
                    color: Style.bar_workspace_focused
                    x: root.vertical ? -2 : app.cut
                    y: root.vertical ? app.cut : -2
                    width: root.vertical ? root.glyph + 4 : 1
                    height: root.vertical ? 1 : root.glyph + 4
                }
            }
        }
    }

    // The brackets. Their place is the focused box plus what is left of the flight from the last one, so they ride a box
    // that moves or grows under them.
    Item {
        id: brackets

        readonly property int arm: 5
        readonly property int rest_spread: 2
        readonly property rect target: root.focused_cell ? brackets.box_of(root.focused_cell) : Qt.rect(0, 0, 0, 0)
        property rect flown_from: Qt.rect(0, 0, 0, 0)
        property real remaining: 0
        property real spread: brackets.rest_spread
        readonly property rect spot: Qt.rect(brackets.target.x + brackets.flown_from.x * brackets.remaining, brackets.target.y + brackets.flown_from.y * brackets.remaining, brackets.target.width + brackets.flown_from.width * brackets.remaining, brackets.target.height + brackets.flown_from.height * brackets.remaining)

        function box_of(cell) {
            return Qt.rect(cell.x + cell.body.x, cell.y + cell.body.y, cell.body.width, cell.body.height);
        }

        // Without `travel` they only open and close, on the box itself.
        function fly_to(cell, travel) {
            flight.stop();
            const from = brackets.spot, to = brackets.box_of(cell);
            brackets.flown_from = travel ? Qt.rect(from.x - to.x, from.y - to.y, from.width - to.width, from.height - to.height) : Qt.rect(0, 0, 0, 0);
            brackets.remaining = 1;
            flight.start();
            if (!root.live) brackets.land();
        }

        function land() {
            if (flight.running) flight.complete();
        }

        visible: !!root.focused_cell
        z: 3
        x: Math.round(brackets.spot.x - brackets.spread)
        y: Math.round(brackets.spot.y - brackets.spread)
        width: Math.round(brackets.spot.width + 2 * brackets.spread)
        height: Math.round(brackets.spot.height + 2 * brackets.spread)

        SequentialAnimation {
            id: flight

            ParallelAnimation {
                NumberAnimation { target: brackets; property: "remaining"; to: 0; duration: 180; easing.type: Easing.OutCubic }
                NumberAnimation { target: brackets; property: "spread"; to: 6; duration: 60 }
            }
            NumberAnimation { target: brackets; property: "spread"; to: 0; duration: 70; easing.type: Easing.InQuad }
            NumberAnimation { target: brackets; property: "spread"; to: brackets.rest_spread; duration: 90; easing.type: Easing.OutQuad }
        }

        Repeater {
            model: 4

            Item {
                id: corner
                required property int index
                readonly property bool east: corner.index % 2 === 1
                readonly property bool low: corner.index >= 2
                readonly property color ink: root.focused_cell ? root.mark_or_accent(root.focused_cell) : "transparent"
                x: corner.east ? brackets.width - brackets.arm : 0
                y: corner.low ? brackets.height - brackets.arm : 0

                Rectangle {
                    color: corner.ink
                    y: corner.low ? brackets.arm - 1 : 0
                    width: brackets.arm
                    height: 1
                }

                Rectangle {
                    color: corner.ink
                    x: corner.east ? brackets.arm - 1 : 0
                    width: 1
                    height: brackets.arm
                }
            }
        }
    }
}
