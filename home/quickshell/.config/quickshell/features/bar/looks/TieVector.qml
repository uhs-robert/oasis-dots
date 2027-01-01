import QtQuick
import QtQuick.Shapes
import qs.theme

// TIE's targeting computer: a vector octagon per workspace, an empty one a small diamond. A switch re-strikes the new
// outline with the beam while the computer's two lines close on its centre; icons switch on and off the way a vector
// tube does, from a point through a line.
AnimatedLook {
    id: root

    readonly property int cell_gap: root.small ? 6 : 8
    readonly property int pill_across: root.small ? 20 : 22
    readonly property color vector: root.pill_tokens.bar_workspace_ring
    readonly property color lock: Theme.theme_label

    thick: root.pill_across
    glyph: root.small ? 16 : 19
    icon_gap: 6
    cell_ms: 400
    icon_ms: 200
    room_ms: 140
    room_hold: 0.3
    gain_ms: 200
    loss_ms: 220

    delegate: AnimatedCell {
        id: cell

        // The 8 px a focused (or shown) workspace is longer by, 0 to 1.
        readonly property real stretch: stretch_progress.value
        readonly property real len: Math.round(Math.max(root.pill_across, icons.length + 12 + 8 * cell.stretch))
        // A workspace that appears: its room opens, the outline is drawn round, then the icons switch on. One that goes
        // shrinks to a point.
        readonly property real laid: cell.leaving ? cell.present : root.unit(cell.present / 0.3)
        readonly property real drawn: cell.leaving ? 1 : root.unit((cell.present - 0.2) / 0.5)
        readonly property real icons_on: cell.leaving ? 1 : root.unit((cell.present - 0.6) / 0.4)
        readonly property color edge: cell.tone({
            attention: root.lock,
            focused: root.pill_tokens.bar_workspace_focused,
            rest: Qt.alpha(root.vector, cell.empty ? 0.6 : 1)
        })

        look: root
        raised: cell.active
        extent: Math.round((cell.len + root.cell_gap) * cell.laid)
        body: root.place(root.cell_gap / 2, 0, cell.len, root.pill_across)

        onRaisedChanged: stretch_progress.run(cell.raised ? 1 : 0, 180)
        onEmptyChanged: form_progress.run(cell.empty ? 0 : 1, 200)
        // From `count`, since `empty` may not be set yet.
        Component.onCompleted: {
            stretch_progress.value = cell.raised ? 1 : 0;
            form_progress.value = cell.count > 0 ? 1 : 0;
        }

        Progress {
            id: stretch_progress
            live: root.live
            easing.type: Easing.OutCubic
        }

        // 0 the empty diamond, 1 the octagon.
        Progress {
            id: form_progress
            live: root.live
            easing.type: Easing.OutCubic
        }

        Item {
            id: pill

            // The chamfer runs from half the pill, which makes it a diamond, to the octagon's 4.
            readonly property real chamfer: Math.min(root.pill_across / 2 - (root.pill_across / 2 - 4) * form_progress.value, pill.width / 2, pill.height / 2)
            readonly property real around: 2 * (pill.width + pill.height) - 8 * pill.chamfer + 4 * pill.chamfer * Math.SQRT2
            readonly property string outline: "M" + pill.chamfer + " 0.5H" + (pill.width - pill.chamfer) + "L" + (pill.width - 0.5) + " " + pill.chamfer + "V" + (pill.height - pill.chamfer) + "L" + (pill.width - pill.chamfer) + " " + (pill.height - 0.5) + "H" + pill.chamfer + "L0.5 " + (pill.height - pill.chamfer) + "V" + pill.chamfer + "Z"

            x: cell.body.x
            y: cell.body.y
            width: cell.body.width
            height: cell.body.height
            scale: cell.leaving ? cell.present : 1
            visible: cell.laid > 0.05

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillColor: cell.tone({
                        mark: cell.mark,
                        focused: root.pill_tokens.bar_workspace_focused,
                        shown: root.host.shown_color(root.pill_tokens.bar_workspace_active),
                        rest: "transparent"
                    })
                    PathSvg { path: pill.outline }
                }

                // HoverTint's tint, in the outline's shape.
                ShapePath {
                    strokeWidth: -1
                    fillColor: Qt.alpha(Theme.fg_core, cell.hovered && !cell.active ? 0.1 : 0)
                    PathSvg { path: pill.outline }
                }

                // The fill draining out of the workspace just left.
                ShapePath {
                    strokeWidth: -1
                    fillColor: Qt.alpha(root.pill_tokens.bar_workspace_focused, cell.focused ? 0 : Math.pow(1 - cell.lost, 2))
                    PathSvg { path: pill.outline }
                }

                ShapePath {
                    strokeWidth: 1
                    strokeColor: cell.alert_live ? "transparent" : cell.edge
                    fillColor: "transparent"
                    strokeStyle: cell.drawn < 1 ? ShapePath.DashLine : ShapePath.SolidLine
                    dashPattern: [pill.around * cell.drawn, pill.around]
                    PathSvg { path: pill.outline }
                }

                // The beam re-striking the outline: one bright dash running it once.
                ShapePath {
                    strokeWidth: 2
                    strokeColor: cell.focused && cell.gained < 1 ? Theme.fg_strong : "transparent"
                    fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [5, Math.max(1, pill.around / 2 - 5)]
                    dashOffset: -cell.gained * pill.around / 2
                    PathSvg { path: pill.outline }
                }
            }

            // Marching dashes while the mark lasts.
            Loader {
                anchors.fill: parent
                active: cell.alert_live
                sourceComponent: Shape {
                    id: march
                    property int step: 0
                    preferredRendererType: Shape.CurveRenderer

                    // Whole pixels at 20 a second: a frame-rate animation repaints three times as often to the same
                    // effect.
                    Timer {
                        running: true
                        interval: 50
                        repeat: true
                        onTriggered: march.step = (march.step + 1) % 8
                    }

                    ShapePath {
                        strokeWidth: 1
                        strokeColor: cell.edge
                        fillColor: "transparent"
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [4, 4]
                        dashOffset: march.step
                        PathSvg { path: pill.outline }
                    }
                }
            }

            // The targeting computer's lines closing on the centre.
            Repeater {
                model: 2

                Item {
                    id: line
                    required property int index
                    readonly property real closed: cell.gained * cell.gained
                    readonly property real along: (line.index === 0 ? line.closed : 2 - line.closed) * cell.len / 2
                    visible: cell.focused && cell.gained < 1
                    x: root.vertical ? 0 : Math.round(line.along)
                    y: root.vertical ? Math.round(line.along) : 0

                    // Green past the pill's edges, dark over the fill.
                    Rectangle {
                        x: root.vertical ? -4 : 0
                        y: root.vertical ? 0 : -4
                        width: root.vertical ? root.pill_across + 8 : 1
                        height: root.vertical ? 1 : root.pill_across + 8
                        color: root.vector
                    }

                    Rectangle {
                        x: root.vertical ? 1 : 0
                        y: root.vertical ? 0 : 1
                        width: root.vertical ? root.pill_across - 2 : 1
                        height: root.vertical ? 1 : root.pill_across - 2
                        color: Theme.bg_crust
                    }
                }
            }
        }

        AnimatedIcons {
            id: icons
            readonly property rect spot: root.place(root.cell_gap / 2 + Math.round((cell.len - icons.length) / 2), Math.round((root.pill_across - root.glyph) / 2), icons.length, root.glyph)
            cell: cell
            x: spot.x
            y: spot.y
            scale: pill.scale
            visible: pill.visible
            more_room: 18
            more.color: root.vector
            more.font.pixelSize: 10
            more.font.bold: true

            delegate: AnimatedIcon {
                id: app
                run: icons

                // How far the tube has switched on.
                readonly property real on: Math.min(app.leaving ? root.unit((app.present - root.room_hold) / (1 - root.room_hold)) : app.present, cell.icons_on)
                readonly property real wide: root.unit(app.on / 0.4)
                readonly property real tall: root.unit((app.on - 0.4) / 0.6)

                art.visible: app.on > 0 && app.room > 0.4
                art.transform: Scale {
                    origin.x: root.glyph / 2
                    origin.y: root.glyph / 2
                    xScale: Math.max(0.1, app.wide)
                    yScale: Math.max(0.08, app.tall)
                }
                icon.icon_opacity: cell.focused ? 1 : 0.85

                // Outside `art`, which is squashed.
                Rectangle {
                    parent: app
                    visible: app.on > 0 && app.on < 0.7 && app.room > 0.4
                    x: root.glyph / 2 - width / 2
                    y: root.glyph / 2 - height / 2
                    width: Math.max(2, root.glyph * app.wide)
                    height: app.tall > 0 ? 1 : 2
                    color: cell.focused ? Theme.bg_crust : Theme.fg_strong
                    opacity: 1 - app.tall
                }
            }
        }
    }
}
