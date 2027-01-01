import QtQuick
import QtQuick.Effects
import qs.theme
import "Switching.js" as Switching

// PS1's tactics map: an isometric slab per workspace with its apps standing on it as units. The focused slab climbs a
// step and the blue move grid spreads over it; an alert puts the red attack grid on it under an "!". Everything moves
// in whole pixels, the way the console's vertices did.
AnimatedLook {
    id: root

    readonly property int face: root.compact ? 8 : 10
    readonly property int depth: root.compact ? 2 : 3
    readonly property int rise: 3
    // The height of the pointed ends of an upright slab's top face.
    readonly property int point: 7
    readonly property int column: Math.min(30, root.thick)
    readonly property int between: 6

    // Ordered dithers in 2px squares, keeping 0, 4, 8 and 12 of each 16, as tiling masks a unit dissolves through.
    readonly property var dithers: [0, 4, 8, 12].map(level => {
        const bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
        let d = "M0 0";
        for (let i = 0; i < 16; i++)
            if (bayer[i] < level) d += "M" + (i % 4) * 2 + " " + Math.floor(i / 4) * 2 + "h2v2h-2z";
        return "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'><path d='" + d + "' fill='#fff'/></svg>");
    })

    function unit(value) {
        return Switching.clamp(value, 0, 1);
    }

    thick: root.vertical ? root.column_width : root.row_height
    glyph: root.compact ? 15 : 17
    icon_gap: 2
    cell_ms: 480
    icon_ms: 260
    room_ms: 140
    room_hold: 0.3
    room_step: 1
    // A unit's hop, and the wait of the last of eight for its turn.
    gain_ms: 420
    lit_ms: 120
    unlit_ms: 120

    delegate: AnimatedCell {
        id: cell

        readonly property int run: Math.round(icons.length)
        readonly property int content: root.vertical ? (cell.empty ? 2 * root.point : cell.run + 8) + root.depth + root.rise : cell.empty ? 2 * root.face + 4 : cell.run + root.face + 6
        // A slab loads the way the console drew one: wireframe, top face, sides, then its units.
        readonly property real laid: root.unit(cell.present / 0.3)
        readonly property int built: cell.present < 0.38 ? 0 : cell.present < 0.5 ? 1 : 2
        readonly property real units_in: root.unit((cell.present - 0.5) / 0.5)
        // Eased out both ways.
        readonly property int lift: Math.round(root.rise * (cell.focused ? 1 - (1 - cell.lit) * (1 - cell.lit) : cell.lit * cell.lit))
        readonly property bool gridded: cell.focused || cell.attention || cell.special
        // In quarter steps, from half width in the first frame.
        readonly property real spread: !cell.gridded && grid_progress.value <= 0 ? 0 : Math.max(0.5, Math.ceil(grid_progress.value * 4) / 4)
        // The slab and its units give a pixel as a new unit lands.
        readonly property int dip: land_progress.value < 1 && land_progress.value * 260 >= 190 ? 1 : 0
        readonly property real pulse: breathing.item ? breathing.item.pulse : 1
        readonly property color grid_color: cell.attention ? Theme.red : cell.special ? cell.mark : Theme.blue

        look: root
        extent: Math.round((cell.content + root.between) * cell.laid)
        body: root.place(root.between / 2, 0, cell.content, root.thick)

        onGriddedChanged: grid_progress.run(cell.gridded ? 1 : 0, cell.gridded ? 60 : 150)
        onWindow_opened: land_progress.replay(260)
        onAttentionChanged: if (cell.attention) bang_progress.replay(230)
        Component.onCompleted: grid_progress.value = cell.gridded ? 1 : 0

        Progress { id: grid_progress; live: root.live }
        Progress { id: land_progress; live: root.live }
        Progress { id: bang_progress; live: root.live }

        // The attack grid breathes while the mark lasts, on AC power only.
        Loader {
            id: breathing
            active: cell.alert_live
            sourceComponent: Item {
                id: breath
                property real pulse: 1

                SequentialAnimation {
                    running: true
                    loops: Animation.Infinite
                    NumberAnimation { target: breath; property: "pulse"; to: 0; duration: 450; easing.type: Easing.InOutSine }
                    NumberAnimation { target: breath; property: "pulse"; to: 1; duration: 450; easing.type: Easing.InOutSine }
                }
            }
        }

        // Cuts the art to the room along the bar while it opens. Not the cell, whose click area a clip would cut too.
        Item {
            readonly property int overhang: 14
            x: root.vertical ? -overhang : 0
            y: root.vertical ? 0 : -overhang
            width: cell.width + (root.vertical ? 2 * overhang : 0)
            height: cell.height + (root.vertical ? 0 : 2 * overhang)
            clip: cell.present < 1

            Item {
                x: -parent.x
                y: -parent.y

                Ps1Slab {
                    id: slab
                    upright: root.vertical
                    x: root.vertical ? Math.round((root.thick - root.column) / 2) : root.between / 2
                    y: root.vertical ? root.between / 2 + cell.dip : root.thick - 2 - slab.height + cell.dip
                    width: root.vertical ? root.column : cell.content
                    height: root.vertical ? cell.content : root.face + root.depth + root.rise
                    face: root.face
                    depth: root.depth
                    rise: root.rise
                    point: root.point
                    empty: cell.empty
                    hovered: cell.hovered && !cell.active
                    lift: cell.lift
                    built: cell.built
                    spread: cell.built < 2 ? 0 : cell.spread
                    grid: cell.grid_color
                    grid_alpha: cell.attention ? 0.12 + 0.5 * cell.pulse : 0.42
                    grid_line: cell.attention ? Qt.alpha(Theme.bright_red, 0.35 + 0.65 * cell.pulse) : cell.special ? cell.mark : Theme.bright_blue
                    seams: {
                        const out = [];
                        // From the slab's start, or the start of an upright top face.
                        let at = root.vertical ? 4 : icons.x - slab.x;
                        for (let i = 0; i < icons.count - 1; i++) {
                            const icon = icons.icon_at(i);
                            if (!icon) continue;
                            at += icon.along;
                            if (icon.room > 0.9 && icons.icon_at(i + 1) && icons.icon_at(i + 1).room > 0) out.push(at - root.icon_gap / 2);
                        }
                        return out;
                    }
                }
            }
        }

        AnimatedIcons {
            id: icons

            // The units' feet are on the middle of the top face.
            readonly property int stand: root.vertical ? root.between / 2 + root.rise + 4 : root.thick - 2 - root.depth - root.face + root.face / 2 + 1 - root.glyph

            cell: cell
            x: root.vertical ? Math.round((root.thick - root.glyph) / 2) : root.between / 2 + Math.round((cell.content - cell.run) / 2)
            y: icons.stand - cell.lift + cell.dip
            more_room: root.vertical ? 12 : 16
            more.color: Style.bar_fg
            more.font.pixelSize: 12
            more.font.bold: true
            more.style: Text.Outline
            more.styleColor: Theme.bg_shadow

            delegate: AnimatedIcon {
                id: app
                run: icons

                readonly property int order: Math.min(app.index, 8)
                readonly property bool going: app.leaving || cell.leaving
                readonly property real p: Math.min(app.present, root.unit(cell.units_in * 1.6 - Math.min(app.index, 4) * 0.15))
                // Dropped in from above, and off upward in a dither.
                readonly property int fall: app.going ? -Math.round((1 - app.p) * 5) : -Math.round(12 * Math.pow(1 - root.unit(app.p / 0.7), 2))
                // Which of `dithers` it shows through; 4 is whole.
                readonly property int level: app.going ? Math.round(root.unit((app.p - 0.3) / 0.7) * 4) : 4
                // The units come to attention one after the other as their slab is picked.
                readonly property real since: cell.gained * root.gain_ms - app.order * 35
                readonly property int hop: !cell.focused || app.since < 0 || app.since >= 140 ? 0 : app.since < 50 ? -2 : app.since < 100 ? -3 : -1

                art.visible: app.p > 0.02 && app.room > 0.5
                art.y: app.fall + app.hop
                art.opacity: !app.going && app.p < 0.35 ? 0.5 : cell.focused ? 1 : 0.8
                art.layer.enabled: app.level < 4
                art.layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: mask
                }
                icon.icon_opacity: cell.special && !cell.focused ? 0.6 : 1

                Item {
                    id: mask
                    parent: app
                    visible: false
                    width: root.glyph
                    height: root.glyph
                    layer.enabled: app.level < 4

                    Image {
                        anchors.fill: parent
                        fillMode: Image.Tile
                        smooth: false
                        source: app.level < 4 ? root.dithers[app.level] : ""
                    }
                }
            }
        }

        // The "!" over a slab that wants attention: it pops once, then stands still.
        Text {
            readonly property real t: bang_progress.value * 230
            visible: cell.attention
            x: root.vertical ? slab.x + slab.width - 9 : root.between / 2 + cell.content - 11
            y: root.vertical ? -1 : icons.stand - 6
            z: 3
            text: "!"
            color: Theme.red
            font.family: Style.font_family
            font.pixelSize: 18
            font.bold: true
            style: Text.Outline
            styleColor: Theme.bg_shadow
            transformOrigin: Item.Bottom
            scale: t < 110 ? 0.2 + 1.3 * (1 - Math.pow(1 - t / 110, 2)) : 1.5 - 0.5 * Switching.ease((t - 110) / 120)
        }
    }
}
