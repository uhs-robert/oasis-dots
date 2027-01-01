import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.effects
import qs.styles.ff7.widgets as Ff7
import "Switching.js" as Switching
import "../../../styles/ff7/widgets/Materia.js" as Materia

// FF7's weapon slot bar: a socket per window with a materia orb behind its icon, sockets linked in pairs. The focused
// workspace's sockets are ringed at once and a glint runs over its orbs; an opening window's orb drops into a new
// socket with a flash; an alert makes the rings breathe.
AnimatedLook {
    id: root

    readonly property int slot: root.compact ? 22 : 24
    readonly property int orb_icon: root.compact ? 10 : 12
    readonly property int between: root.compact ? 10 : 12
    readonly property color socket_edge: Qt.tint(Theme.fg_dim, Qt.alpha(Theme.bg_surface, 0.3))
    readonly property color alarm: Theme.theme_label

    function unit(value) {
        return Switching.clamp(value, 0, 1);
    }

    // A four-point sparkle of radius r about the origin.
    function sparkle(r) {
        const k = r * 0.16;
        return "M0 " + -r + "Q" + k + " " + -k + " " + r + " 0Q" + k + " " + k + " 0 " + r + "Q" + -k + " " + k + " " + -r + " 0Q" + -k + " " + -k + " 0 " + -r + "Z";
    }

    thick: root.slot
    glyph: root.slot
    icon_gap: 6
    cell_ms: 540
    icon_ms: 380
    room_ms: 170
    room_hold: 0.3
    // A glint, and the wait of the last of eight orbs for its turn.
    gain_ms: 680
    // The old ring: short, so two workspaces never look ringed.
    loss_ms: 60

    // The recessed strip the sockets sit in.
    Ff7.WeaponBar {
        x: root.vertical ? -2 : 0
        y: root.vertical ? 0 : -2
        width: root.vertical ? root.thick + 4 : root.length
        height: root.vertical ? root.length : root.thick + 4
    }

    delegate: AnimatedCell {
        id: cell

        readonly property real run: Math.max(root.slot, icons.length)
        // The strip extends first, then the orbs set in.
        readonly property real laid: 1 - Math.pow(1 - root.unit(cell.present / 0.4), 3)
        readonly property real setting: root.unit((cell.present - 0.4) / 0.6)
        // How strongly it wears the ready ring. The one that had the focus starts dim and is out in a few frames.
        readonly property real ring: cell.focused ? 1 : 0.25 * (1 - cell.lost)
        readonly property color lit_ring: cell.special ? cell.mark : Theme.theme_secondary
        // Of a socket that no alert has.
        readonly property color edge: cell.special ? cell.mark : Qt.tint(cell.shown || cell.hovered && !cell.focused ? Style.frame_border_color : root.socket_edge, Qt.alpha(Theme.theme_secondary, cell.ring))
        // In steps, so the bar repaints on a step and not on every frame.
        readonly property real breath: breathing.item ? Math.round(breathing.item.breath * 8) / 8 : 1
        readonly property color socket_ring: cell.attention ? root.alarm : cell.edge
        readonly property color halo: cell.attention ? Qt.alpha(root.alarm, cell.alert_live ? 0.05 + 0.95 * cell.breath : 0.35) : Qt.alpha(cell.lit_ring, 0.35 * cell.ring)
        readonly property int swell: cell.alert_live ? Math.round(2 * cell.breath) : 0
        readonly property var orb_names: {
            const classes = [];
            for (let i = 0; i < icons.count; i++) {
                const icon = icons.icon_at(i);
                classes.push(icon ? icon.app_class : "");
            }
            return Materia.slot_names(classes);
        }

        look: root
        extent: Math.round((cell.run + root.between) * cell.laid)
        body: root.place(root.between / 2, 0, cell.run, root.slot)
        body_radius: root.slot / 2

        Loader {
            id: breathing
            active: cell.alert_live
            sourceComponent: Item {
                id: breathe
                property real breath: 1

                SequentialAnimation {
                    running: true
                    loops: Animation.Infinite
                    NumberAnimation { target: breathe; property: "breath"; to: 0.15; duration: 520; easing.type: Easing.InOutSine }
                    NumberAnimation { target: breathe; property: "breath"; to: 1; duration: 520; easing.type: Easing.InOutSine }
                }
            }
        }

        // Cuts the art to the room along the bar while it opens. Not the cell, whose click area a clip would cut too.
        Item {
            readonly property int overhang: 8
            x: root.vertical ? -overhang : 0
            y: root.vertical ? 0 : -overhang
            width: cell.width + (root.vertical ? 2 * overhang : 0)
            height: cell.height + (root.vertical ? 0 : 2 * overhang)
            clip: cell.present < 1

            Item {
                x: -parent.x + (root.vertical ? 0 : root.between / 2)
                y: -parent.y + (root.vertical ? root.between / 2 : 0)

                // The bare socket of an empty workspace.
                Item {
                    visible: icons.length < 1
                    width: root.slot
                    height: root.slot

                    Ff7Socket {
                        anchors.fill: parent
                        edge: cell.socket_ring
                        halo: cell.halo
                        swell: cell.swell
                        depth: 0.7
                    }
                }

                // Link bars joining the sockets in pairs.
                Repeater {
                    model: Math.floor(icons.count / 2)

                    Rectangle {
                        id: link
                        required property int index
                        readonly property Item a: icons.icon_at(link.index * 2)
                        readonly property Item b: icons.icon_at(link.index * 2 + 1)
                        readonly property real from: link.a ? link.a.start + root.slot / 2 : 0
                        readonly property real span: link.a && link.b ? link.b.start + root.slot / 2 - link.from : 0

                        visible: !!link.a && !!link.b && link.a.room > 0.3 && link.b.room > 0.3
                        opacity: link.a && link.b ? Math.min(link.a.socket, link.b.socket) : 0
                        x: root.vertical ? (root.slot - 6) / 2 : link.from
                        y: root.vertical ? link.from : (root.slot - 6) / 2
                        width: root.vertical ? 6 : link.span
                        height: root.vertical ? link.span : 6
                        color: cell.attention ? Qt.darker(root.alarm, 1.35) : cell.special ? Qt.darker(cell.mark, 1.35) : Qt.tint(root.socket_edge, Qt.alpha(Theme.theme_secondary_strong, cell.ring))

                        Rectangle {
                            width: root.vertical ? 1 : parent.width
                            height: root.vertical ? parent.height : 1
                            color: Qt.alpha(Theme.fg_strong, 0.3)
                        }
                    }
                }
            }
        }

        AnimatedIcons {
            id: icons
            cell: cell
            x: root.vertical ? 0 : root.between / 2
            y: root.vertical ? root.between / 2 : 0
            more_room: root.vertical ? 20 : 26
            more.color: Style.bar_fg
            more.font.bold: true

            delegate: AnimatedIcon {
                id: app
                run: icons

                // A closed window takes its class with it, and its orb's colour must outlast it.
                property string app_class: ""
                // Often still empty for a window that has just opened.
                readonly property string live_class: app.icon.toplevel ? root.host.class_of(app.icon.toplevel) : ""
                property string orb_name: ""
                readonly property string named: cell.orb_names[app.index] || ""
                readonly property color orb_color: Style.materia_palette.days[app.orb_name] || Theme.ok
                readonly property bool going: app.leaving || cell.leaving
                // Its turn to set in as its workspace appears.
                readonly property real turn: root.unit(cell.setting * (icons.count * 0.5 + 1) - app.index * 0.5)
                readonly property real p: Math.min(app.present, cell.leaving || cell.present < 1 ? app.turn : 1)
                // The socket first, then the orb: dropping in with a flash, or lifting out.
                readonly property real socket: app.leaving ? root.unit((app.present - 0.12) / 0.3) : root.unit(app.present / 0.3) * root.unit(app.room * 2 - 0.6)
                readonly property real orb_t: app.going ? root.unit((app.p - 0.45) / 0.55) : root.unit((app.p - 0.25) / 0.37)
                readonly property real drop: app.going ? -8 * (1 - app.orb_t) : -11 * Math.pow(1 - app.orb_t, 2)
                readonly property real flash: app.going || app.p >= 1 || app.p < 0.62 ? 0 : 1 - (app.p - 0.62) / 0.38
                // The light passing over each orb in turn as its workspace is picked.
                readonly property real glint: cell.focused ? root.unit((cell.gained * root.gain_ms - Math.min(app.index, 8) * 55) / 240) : 0
                readonly property real shine: Math.sin(Math.PI * app.glint)

                onNamedChanged: if (!app.going && app.named) app.orb_name = app.named
                onLive_classChanged: if (app.live_class) app.app_class = app.live_class
                Component.onCompleted: if (app.live_class) app.app_class = app.live_class

                // The whole socket takes clicks; the app sits small in the middle of its orb.
                icon.width: root.slot
                icon.height: root.slot
                icon.glyph: root.orb_icon
                icon.z: 3
                icon.opacity: app.orb_t
                icon.icon_opacity: cell.special && !cell.focused ? 0.6 : 1
                icon.transform: Translate {
                    x: root.vertical ? app.drop : 0
                    y: root.vertical ? 0 : app.drop
                }

                Ff7Socket {
                    anchors.fill: parent
                    opacity: app.socket
                    edge: cell.socket_ring
                    halo: cell.halo
                    swell: cell.swell
                }

                Item {
                    x: 3 + (root.vertical ? app.drop : 0)
                    y: 3 + (root.vertical ? 0 : app.drop)
                    width: root.slot - 6
                    height: root.slot - 6
                    opacity: app.orb_t

                    MateriaOrb {
                        anchors.fill: parent
                        glow: false
                        color: app.orb_color
                    }

                    // The flash as the orb seats, and the glint.
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: Theme.fg_strong
                        opacity: Math.max(app.flash * 0.85, app.shine * 0.4)
                    }
                }

                Rectangle {
                    visible: app.flash > 0
                    anchors.centerIn: parent
                    width: root.slot + 10 * (1 - app.flash)
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.alpha(app.orb_color, app.flash * 0.8)
                }

                Shape {
                    visible: app.shine > 0.01
                    z: 4
                    x: 8
                    y: 7
                    opacity: app.shine
                    scale: 0.3 + 0.7 * app.shine
                    rotation: 45 * app.glint
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: -1
                        fillColor: Theme.fg_strong
                        PathSvg { path: root.sparkle(8) }
                    }
                }
            }
        }
    }
}
