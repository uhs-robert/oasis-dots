import QtQuick
import qs.theme
import qs.ui.effects
import "../../../styles/nes/widgets/Slimes.js" as Slimes

// NES's slime party: a slime leads each workspace's apps and rests until something happens. The newly crowned one hops
// twice, an alerted one turns red and hops on a beat. All in sprite pixels and 50 ms frames.
AnimatedLook {
    id: root

    // Art drops to 1x on a bar too short for the 2x slime, e.g. NeoVim's 24 px bar borrowing it.
    readonly property bool tiny: root.compact || (root.vertical ? root.column_width < 24 : root.bar_height < 32)
    readonly property int pixel: root.tiny ? 1 : 2
    readonly property int slime: Slimes.SIZE * root.pixel
    // Between cells, half of it at each end of one.
    readonly property int apart: 8
    readonly property int pill: Math.min(30, root.thick)
    // A frame is [pose, lift in sprite pixels]; pose 1 is squashed, 2 stretched.
    readonly property var hop: [[1, 0], [2, 1], [0, 2], [0, 2], [0, 2], [0, 2], [2, 1], [1, 0]]
    readonly property var drop: [[2, 8], [2, 5], [2, 2], [1, 0], [1, 0], [0, 1], [0, 0]]

    function colors(body, shine) {
        return [Style.pal.bg_crust, Style.pal.fg_strong, Style.pal.yellow, Style.pal.bright_yellow, body, shine, Style.pal.fg_dim, Style.pal.red];
    }

    // Squash drops a body row and stretch repeats one, so the slime stays on its feet.
    function posed(rows, pose) {
        const out = rows.slice();
        if (pose === 1) out.splice(8, 1);
        else if (pose === 2) out.splice(5, 0, rows[5]);
        return out;
    }

    thick: root.vertical ? root.column_width : root.row_height
    glyph: root.tiny ? 14 : 16
    icon_gap: 2
    cell_ms: 460
    icon_ms: 240
    room_ms: 120
    room_easing: Easing.Linear
    room_step: 2
    room_hold: 0.2

    delegate: AnimatedCell {
        id: cell

        readonly property int run: icons.length > 0 ? Math.round(icons.length) + 6 : 2
        readonly property int content: root.slime + (root.vertical ? 4 : 2) + cell.run
        // The room opens before the slime drops in. A workspace that goes flickers out whole first, and only then closes
        // its room, which would cut a slime still drawn in half.
        readonly property real laid: Math.min(1, cell.present / (cell.leaving ? 0.45 : 0.25))
        readonly property bool drawn: !cell.leaving || cell.present > 0.45 && Math.floor(cell.present * 18) % 2 === 1
        readonly property bool slime_in: cell.present > 0.25

        property var frames: []
        readonly property int frame: Math.floor(hopping.value * cell.frames.length)
        readonly property int pose: cell.frame < cell.frames.length ? cell.frames[cell.frame][0] : 0
        readonly property int lift: cell.frame < cell.frames.length ? cell.frames[cell.frame][1] : 0

        function play(frames) {
            hopping.stop();
            hopping.value = 0;
            cell.frames = frames;
            hopping.run(1, frames.length * 50);
        }

        look: root
        extent: Math.round((root.apart + cell.content) * cell.laid / 2) * 2
        body: root.place(root.apart / 2, 0, cell.content, root.thick)

        onFocusedChanged: {
            // Gated so the cells a bar starts with, or a style change brings, show no entrance.
            if (root.live && cell.focused) cell.play(root.hop.concat(root.hop));
            else if (!cell.alert_live) hopping.land();
        }
        onAlert_liveChanged: if (!cell.alert_live && !cell.focused) hopping.land()
        onSlime_inChanged: if (root.live && cell.slime_in && !cell.leaving) cell.play(root.drop)
        onWindow_opened: if (!hopping.running) cell.play(root.hop)

        Progress {
            id: hopping
            live: root.live
        }

        Loader {
            active: cell.alert_live
            sourceComponent: Item {
                Timer {
                    running: true
                    interval: 700
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: cell.play(root.hop)
                }
            }
        }

        Item {
            width: cell.width
            height: cell.height
            clip: cell.laid < 1
            visible: cell.drawn

            Item {
                id: pill
                x: root.vertical ? Math.round((root.thick - root.pill) / 2) : root.apart / 2
                y: root.vertical ? root.apart / 2 : Math.round((root.thick - root.pill) / 2)
                width: root.vertical ? root.pill : cell.content
                height: root.vertical ? cell.content : root.pill

                PixelSprite {
                    id: sprite
                    visible: cell.slime_in || cell.leaving
                    x: root.vertical ? Math.round((pill.width - root.slime) / 2) : root.pixel
                    // Feet just above the underline on a row.
                    y: (root.vertical ? 2 + root.slime : pill.height - 4) - height - cell.lift * root.pixel
                    pixel: root.pixel
                    colors: cell.attention ? root.colors(Style.pal.red, Style.pal.bright_red)
                        : cell.empty ? root.colors(Style.pal.fg_muted, Style.pal.fg_dim)
                        : cell.special ? root.colors(cell.mark, Qt.lighter(cell.mark, 1.25))
                        : root.colors(Style.pal.blue, Style.pal.bright_blue)
                    rows: root.posed(cell.focused ? Slimes.KING_SLIME : Slimes.SLIME, cell.pose)
                }

                // Under a shown workspace; in a column it runs under the slime. Lifted off the pill's bottom edge, which
                // the NES bar's frame rule paints over.
                Rectangle {
                    visible: cell.focused || cell.shown
                    x: root.vertical ? sprite.x : 0
                    y: root.vertical ? root.slime + 3 : pill.height - 4
                    width: root.vertical ? root.slime : pill.width
                    height: 2
                    color: cell.special ? cell.mark : cell.focused ? Style.pal.yellow : Style.pal.blue
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.fg_core
                    opacity: cell.hovered && !cell.focused && !cell.shown ? 0.1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: 150 }
                    }
                }
            }
        }

        AnimatedIcons {
            id: icons
            cell: cell
            visible: cell.drawn
            x: root.vertical ? Math.round((root.thick - root.glyph) / 2) : root.apart / 2 + root.slime + 2 * root.pixel
            // Level with the slime's eyes, which sit low in the pill above its underline.
            y: root.vertical ? root.apart / 2 + root.slime + 8 : Math.round((root.thick - root.glyph) / 2) + root.pixel
            more_room: (root.vertical ? 10 : 18) + root.icon_gap
            more.color: Style.pal.fg_strong
            more.font.family: "Press Start 2P"
            more.font.pixelSize: 8

            delegate: AnimatedIcon {
                id: app
                run: icons

                // In a workspace that is appearing, the apps drop in one after the other.
                readonly property real start: 0.55 + 0.06 * Math.min(app.index, 4)
                readonly property real dropped: cell.leaving ? app.present : Math.min(app.present, Math.max(0, (cell.present - app.start) / (1 - app.start)))
                readonly property bool coming: !app.leaving && !cell.leaving
                // A drop and a stepped bounce on the way in.
                readonly property int fall: !app.coming ? 0 : app.dropped < 0.15 ? -12 : app.dropped < 0.3 ? -8 : app.dropped < 0.45 ? -4 : app.dropped < 0.58 ? 0 : app.dropped < 0.72 ? -4 : app.dropped < 0.86 ? -2 : 0

                // On the way out it flickers, on every other 30 ms frame.
                art.visible: app.room > 0.5 && (app.coming ? app.dropped > 0.02 : !app.leaving || app.dropped > root.room_hold && Math.floor(app.dropped * 8) % 2 === 1)
                art.y: app.fall
                icon.icon_opacity: cell.focused ? 1 : 0.85
            }
        }
    }
}
