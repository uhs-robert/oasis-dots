import QtQuick
import QtQuick.Shapes
import qs.theme

// SNES's world map: level dots on a dotted trail, each with its apps above it (beside it in a column). A switch runs a
// light down the trail to the new level, whose apps resolve through the console's mosaic. Everything moves in whole
// pixels and frames.
AnimatedLook {
    id: root

    readonly property bool low: !root.vertical && root.row_height < 30
    // Before each level, and part of its cell.
    readonly property int lead: 8
    // The trail's centre line across the bar.
    readonly property int line: root.vertical ? 9 : root.row_height - (root.low ? 7 : 9)
    readonly property color gold: Theme.theme_secondary
    readonly property color alarm: Theme.theme_label
    readonly property color trail: Qt.tint(Theme.bg_core, Qt.alpha(Theme.theme_secondary_strong, 0.75))

    // The light: how far behind the focused level it still is, and the head snapped to the trail's 5 px pitch.
    property real run_span: 0
    readonly property real focus_at: root.focused_cell ? root.focused_cell.offset + root.focused_cell.dot_along : 0
    readonly property real run_off: root.run_span * (1 - light.value)
    readonly property real head: Math.round((root.focus_at + root.run_off) / 5) * 5

    // How far behind the head a place along the bar is, or -1 where the light is not.
    function behind_head(at) {
        if (!light.running || !root.focused_cell) return -1;
        const behind = (root.head - at) * (root.run_off > 0 ? -1 : 1);
        return behind >= -2 && behind <= Math.abs(root.run_span) + 2 - Math.abs(root.run_off) ? Math.max(0, behind) : -1;
    }

    thick: root.vertical ? root.column_width : root.row_height
    glyph: root.vertical ? 13 : root.low ? 12 : 15
    icon_gap: 1
    cell_ms: 520
    icon_ms: 300
    room_ms: 140
    room_easing: Easing.Linear
    room_step: 2
    room_hold: 0.35
    gain_ms: 200
    loss_ms: 70

    onFocus_moved: (from, to) => {
        // Restarts from where the head is, not from the level left.
        const start = root.focus_at + root.run_off;
        light.stop();
        root.run_span = from ? start - (to.offset + to.dot_along) : 0;
        if (from) light.replay(280);
    }

    Progress {
        id: light
        live: root.live
        onFinished: if (root.focused_cell) root.focused_cell.press()
    }

    // An oval in whole pixels, centred on its own origin. With a `lift`, only the lit face of that oval, whose underside
    // shows below it. Each row is an item and every level hides some of its ovals, so a hidden oval builds no rows.
    component PixelOval: Item {
        id: oval
        property int wide: 14
        property int high: 9
        property color color: "transparent"
        property int lift: 0

        function span(row) {
            if (row < 0 || row >= oval.high) return 0;
            const t = (row + 0.5 - oval.high / 2) / (oval.high / 2);
            return Math.max(2, Math.round(oval.wide * Math.sqrt(1 - t * t) / 2) * 2);
        }

        Repeater {
            model: oval.visible ? oval.high : 0

            Rectangle {
                required property int index
                x: -width / 2
                y: index - Math.floor(oval.high / 2)
                width: Math.min(oval.span(index), oval.span(index + oval.lift))
                height: 1
                color: oval.color
            }
        }
    }

    delegate: AnimatedCell {
        id: cell

        readonly property int content: root.vertical ? Math.max(18, icons.length + 4) : Math.max(22, icons.length + 8)
        // A workspace that appears: the trail is laid, then the dot pops, then the apps come out. Backwards as it goes.
        readonly property real laid: Math.min(1, cell.present / 0.45)
        readonly property real apps_out: Math.max(0, (cell.present - 0.6) / 0.4)
        readonly property int dot_along: root.vertical ? root.lead + 9 : root.lead + Math.round(cell.content / 2)
        readonly property bool popping: cell.focused && cell.gained < 0.35 || !cell.leaving && cell.present > 0.5 && cell.present < 0.64
        // The apps' blocks, in screen pixels: coarse for a moment as the focus comes or goes.
        readonly property int mosaic: cell.focused ? (cell.gained < 0.35 ? 5 : cell.gained < 0.7 ? 3 : cell.gained < 1 ? 2 : 1) : cell.lost < 1 ? 3 : 1
        // A block struck from below, and a level landed on.
        readonly property int bump: knocked.value < 0.58 ? -3 : knocked.value < 1 ? -1 : 0
        readonly property int press_down: landed.value < 1 ? 1 : 0
        readonly property int phase: alert.item ? alert.item.phase : 0

        function press() {
            landed.replay(80);
        }

        look: root
        extent: Math.round((root.lead + cell.content) * cell.laid / 2) * 2
        body: root.place(root.lead, 0, cell.content, root.thick)

        onWindow_opened: knocked.replay(120)

        Progress {
            id: knocked
            live: root.live
        }

        Progress {
            id: landed
            live: root.live
        }

        // The dot cycles its palette and is knocked once a cycle.
        Loader {
            id: alert
            active: cell.alert_live
            sourceComponent: Item {
                id: cycle
                property int phase: 0

                Timer {
                    running: true
                    interval: 150
                    repeat: true
                    onTriggered: {
                        cycle.phase = (cycle.phase + 1) % 6;
                        if (cycle.phase === 0) knocked.replay(120);
                    }
                }
            }
        }

        Item {
            width: cell.width
            height: cell.height
            clip: cell.laid < 1

            // The trail at rest: 2 px squares at a 5 px pitch, as many as fit whole. One dashed path, not a Repeater, which
            // would build every square again each time the cell changes size.
            Shape {
                id: trail
                readonly property int run: Math.floor((cell.extent - 2) / 5) * 5 + 2
                readonly property rect spot: root.place(0, root.line - 1, 2, 2)
                x: trail.spot.x
                y: trail.spot.y
                visible: trail.run > 0

                ShapePath {
                    strokeColor: root.trail
                    strokeWidth: 2
                    fillColor: "transparent"
                    capStyle: ShapePath.FlatCap
                    strokeStyle: ShapePath.DashLine
                    // In stroke widths: 2 px on, 3 px off.
                    dashPattern: [1, 1.5]
                    startX: root.vertical ? 1 : 0
                    startY: root.vertical ? 0 : 1

                    PathLine {
                        x: root.vertical ? 1 : trail.run
                        y: root.vertical ? trail.run : 1
                    }
                }
            }

            // The squares the light is on, over the trail's.
            Repeater {
                model: light.running ? Math.ceil((root.lead + cell.content) / 5) : 0

                Rectangle {
                    id: step
                    required property int index
                    readonly property real behind: root.behind_head(cell.offset + step.index * 5 + 1)
                    readonly property bool hot: step.behind >= 0 && step.behind <= 9
                    readonly property int side: step.hot ? 4 : 2
                    readonly property rect spot: root.place(step.index * 5 - (step.side - 2) / 2, root.line - step.side / 2, step.side, step.side)

                    visible: step.behind >= 0 && step.index * 5 + 2 <= cell.extent
                    x: step.spot.x
                    y: step.spot.y
                    width: step.side
                    height: step.side
                    color: step.hot ? Theme.fg_strong : root.gold
                }
            }

            Item {
                id: dot

                readonly property rect spot: root.place(cell.dot_along, root.line, 0, 0)
                readonly property real behind: cell.focused ? -1 : root.behind_head(cell.offset + cell.dot_along)
                readonly property bool passed: dot.behind >= 0 && dot.behind <= 14
                readonly property bool solid: !cell.empty || cell.focused || cell.attention
                readonly property bool dimmed: cell.shown && !cell.attention
                readonly property color gold: cell.special ? cell.mark : root.gold
                readonly property color tone: cell.attention ? root.alarm : dot.dimmed ? Qt.tint(dot.gold, Qt.alpha(Theme.bg_core, 0.45)) : dot.gold
                readonly property color face: !cell.attention ? (dot.passed ? Theme.fg_strong : dot.tone) : cell.phase === 1 || cell.phase === 2 ? Theme.fg_strong : cell.phase === 4 ? root.gold : root.alarm
                readonly property color under: Qt.darker(dot.tone, cell.attention ? 1.6 : 1.5)
                readonly property int wide: cell.popping ? 20 : cell.focused ? 18 : 14
                readonly property int high: (cell.popping ? 13 : cell.focused ? 11 : 9) - cell.press_down * 2

                visible: cell.present > 0.5
                x: dot.spot.x
                y: dot.spot.y + cell.bump + cell.press_down

                // The glow of the focused level.
                PixelOval {
                    visible: cell.focused && !cell.popping
                    wide: root.vertical ? 20 : 24
                    high: root.vertical ? 13 : 15
                    color: Qt.alpha(dot.tone, 0.22)
                }

                PixelOval {
                    visible: dot.solid
                    wide: dot.wide + 2
                    high: dot.high + 2
                    color: Theme.bg_shadow
                }

                PixelOval {
                    visible: dot.solid
                    wide: dot.wide
                    high: dot.high
                    color: dot.under
                }

                PixelOval {
                    visible: dot.solid
                    wide: dot.wide
                    high: dot.high
                    lift: 2
                    color: dot.face
                }

                Rectangle {
                    visible: dot.solid && cell.focused
                    x: -4
                    y: -Math.floor(dot.high / 2) + 2
                    width: 5
                    height: 1
                    color: Theme.fg_strong
                }

                // An empty level is a hollow ring.
                Item {
                    visible: !dot.solid

                    PixelOval { wide: 14; high: 10; color: Theme.bg_shadow }
                    PixelOval { wide: 12; high: 8; color: Qt.tint(Theme.bg_core, Qt.alpha(Theme.theme_secondary_strong, 0.7)) }
                    PixelOval { wide: 8; high: 4; color: Theme.bg_core }
                }

                // Shown on a monitor without the focus.
                Rectangle {
                    visible: dot.dimmed && dot.solid
                    x: -7
                    y: Math.ceil(dot.high / 2) + 1
                    width: 14
                    height: 1
                    color: Theme.theme_primary_light
                }
            }
        }

        HoverTint {
            cell: cell
            x: cell.body.x
            y: cell.body.y
            width: cell.body.width
            height: cell.body.height
        }

        AnimatedIcons {
            id: icons
            readonly property rect spot: root.vertical ? root.place(root.lead + 2, root.thick - root.glyph - 1, icons.length, root.glyph) : root.place(root.lead + Math.round((cell.content - icons.length) / 2), Math.max(0, root.line - 23), icons.length, root.glyph)

            cell: cell
            x: icons.spot.x
            y: icons.spot.y
            more_room: (root.vertical ? 10 : 15) + root.icon_gap
            more.color: Theme.theme_primary_light
            more.font.family: "Silkscreen"
            more.font.pixelSize: 8

            delegate: AnimatedIcon {
                id: app
                run: icons

                // Out of the dot as an item out of a struck block, and stomped flat on the way back.
                readonly property real out: Math.min(app.present, cell.apps_out)
                readonly property bool rising: !app.leaving && !cell.leaving
                readonly property int rise: !app.rising ? 0 : app.out < 0.2 ? 12 : app.out < 0.8 ? Math.round(12 * (1 - (app.out - 0.2) / 0.6) / 3) * 3 : app.out < 0.92 ? -2 : 0
                readonly property bool flat: !app.rising && app.out < 0.85

                art.visible: (app.rising ? app.out >= 0.2 : app.out > root.room_hold) && app.room > 0.5
                art.layer.enabled: cell.mosaic > 1
                art.layer.smooth: false
                art.layer.textureSize: Qt.size(Math.ceil(root.glyph / cell.mosaic), Math.ceil(root.glyph / cell.mosaic))
                art.transform: [
                    Translate {
                        x: root.vertical ? -app.rise : 0
                        y: root.vertical ? 0 : app.rise
                    },
                    Scale {
                        origin.x: root.glyph / 2
                        origin.y: root.glyph
                        xScale: app.flat ? 1.2 : 1
                        yScale: app.flat ? 0.27 : 1
                    }
                ]
                icon.icon_opacity: cell.focused ? 1 : 0.6
            }
        }
    }
}
