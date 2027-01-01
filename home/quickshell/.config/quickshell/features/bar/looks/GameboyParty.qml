import QtQuick
import qs.theme
import qs.styles.gameboy.widgets as Gameboy

// Game Boy's party: a ball per workspace with its apps beside it, which on a shown workspace opens into the party box,
// under the menu cursor when it has the focus. Nothing tweens: sizes move in whole pixels and frames, and every fade is
// four steps.
AnimatedLook {
    id: root

    readonly property bool tiny: root.compact || (root.vertical ? root.column_width < 24 : root.row_height < 30)
    // The cursor's lane, along a row and beside a column. It is always there, so the cursor appears without moving
    // anything.
    readonly property int lane: 6
    readonly property int ball: 14
    readonly property int inset: 5
    // Between cells, half of it at each end of one.
    readonly property int apart: 4
    readonly property int box_depth: root.vertical ? Math.min(24, root.thick - root.lane) : Math.min(root.tiny ? 22 : 26, root.row_height)
    // The middle of a ball and its box across the bar.
    readonly property int middle: root.vertical ? root.lane + Math.round((root.thick - root.lane - 2) / 2) : Math.round(root.thick / 2)
    readonly property color alarm: Style.device_model === "dmg" ? Style.pixel_shades[0] : Theme.red

    function between(from, to, ratio) {
        return Math.round(from + (to - from) * ratio);
    }

    thick: root.vertical ? root.column_width : root.row_height
    glyph: root.tiny ? 14 : 16
    icon_gap: 2
    cell_ms: 440
    icon_ms: 240
    room_ms: 120
    room_easing: Easing.Linear
    room_step: 2
    room_hold: 0.05
    // `gained` outlasts the box opening by the 90 ms the icons then hop.
    gain_ms: 290
    lit_ms: 200
    unlit_ms: 140

    delegate: AnimatedCell {
        id: cell

        // 0 a ball with its apps beside it, 1 the open party box, in quarters.
        readonly property real fold: Math.round(Math.min(cell.lit, filled.value) * 4) / 4
        readonly property int closed_length: cell.empty ? root.ball : root.ball + 3 + icons.length
        readonly property int open_length: Math.max(root.ball, icons.length) + (root.vertical ? 8 : 2 * root.inset)
        readonly property int box_length: root.between(cell.closed_length, cell.open_length, cell.fold)
        readonly property int content: (root.vertical ? 0 : root.lane) + cell.box_length
        // Where the ball and the box start along the cell.
        readonly property int head: root.apart / 2 + (root.vertical ? 0 : root.lane)
        readonly property int breadth: root.between(root.ball, root.box_depth, cell.fold)
        // A workspace that appears: its room opens, the ball drops in and bounces, then the apps fade in. One that goes
        // fades out whole and then closes up.
        readonly property real laid: Math.min(1, cell.present / 0.3)
        readonly property var bounce: [-14, -10, -6, -2, 0, -3, -1, 0]
        readonly property int fall: cell.leaving || cell.present >= 1 ? 0 : cell.bounce[Math.max(0, Math.min(7, Math.floor((cell.present - 0.3) / 0.6 * 8)))]
        readonly property real shade: cell.leaving ? Math.ceil(Math.max(0, (cell.present - 0.3) / 0.7) * 4) / 4 : cell.present < 0.3 ? 0 : 1
        readonly property real apps_in: cell.leaving ? 1 : Math.max(0, (cell.present - 0.6) / 0.4)
        readonly property int hop: cell.focused && cell.gained >= root.lit_ms / root.gain_ms && cell.gained < 1 ? -2 : 0

        look: root
        raised: cell.active
        extent: Math.round((root.apart + cell.content) * cell.laid / 2) * 2
        body: root.vertical ? Qt.rect(0, root.apart / 2, root.thick, cell.content) : Qt.rect(root.apart / 2, 0, cell.content, root.thick)

        // A workspace that gets its first window while shown opens its box then.
        onEmptyChanged: filled.run(cell.empty ? 0 : 1, root.lit_ms)
        // Not `empty`, which the base sets only after this. A run from 1 that it started would go on past an assignment
        // here, and flash a box round the ball of a new empty workspace.
        Component.onCompleted: filled.value = cell.count > 0 ? 1 : 0
        onAttentionChanged: if (cell.attention) ballooning.replay(90)

        Progress {
            id: filled
            value: cell.count > 0 ? 1 : 0
            live: root.live
        }

        Progress {
            id: ballooning
            live: root.live
        }

        Item {
            width: cell.width
            height: cell.height
            clip: cell.laid < 1
            opacity: cell.shade

            Gameboy.PartyCursor {
                visible: cell.focused
                x: root.vertical ? 1 : root.apart / 2
                y: root.vertical ? root.apart / 2 + (cell.empty ? 3 : 9) : root.middle - 3
            }

            // The box grows out of the ball's place, and its first frame is a flash.
            Gameboy.PartyBox {
                visible: cell.fold > 0
                x: root.vertical ? root.middle - Math.round(cell.breadth / 2) : cell.head
                y: root.vertical ? cell.head : root.middle - Math.round(cell.breadth / 2)
                width: root.vertical ? cell.breadth : cell.box_length
                height: root.vertical ? cell.box_length : cell.breadth
                selected: cell.focused
                mark: cell.mark
                color: cell.focused && cell.fold <= 0.25 ? Style.pixel_shades[3] : Style.pixel_shades[0]
            }

            Gameboy.PokeBall {
                id: ball
                visible: cell.fold < 0.5
                x: root.vertical ? root.middle - root.ball / 2 : cell.head
                y: (root.vertical ? cell.head : root.middle - root.ball / 2) + cell.fall
                full: !cell.empty
                lit: cell.focused
                mark: cell.mark

                // The ball rocks and rests.
                Loader {
                    active: cell.alert_live
                    sourceComponent: Item {
                        SequentialAnimation {
                            running: true
                            loops: Animation.Infinite

                            PropertyAction { target: ball; property: "rotation"; value: -18 }
                            PauseAnimation { duration: 100 }
                            PropertyAction { target: ball; property: "rotation"; value: 18 }
                            PauseAnimation { duration: 140 }
                            PropertyAction { target: ball; property: "rotation"; value: -10 }
                            PauseAnimation { duration: 100 }
                            PropertyAction { target: ball; property: "rotation"; value: 0 }
                            PauseAnimation { duration: 560 }
                        }

                        Component.onDestruction: ball.rotation = 0
                    }
                }
            }

            Rectangle {
                x: root.vertical ? root.middle - Math.round(root.box_depth / 2) : cell.head
                y: root.vertical ? cell.head : root.middle - Math.round(root.box_depth / 2)
                width: root.vertical ? root.box_depth : cell.box_length
                height: root.vertical ? cell.box_length : root.box_depth
                color: Style.pixel_shades[3]
                opacity: cell.hovered && !cell.focused && !cell.shown ? 0.1 : 0

                Behavior on opacity {
                    NumberAnimation { duration: 150 }
                }
            }
        }

        AnimatedIcons {
            id: icons
            cell: cell
            opacity: cell.shade
            x: root.vertical ? root.middle - root.glyph / 2 : cell.head + root.between(root.ball + 3, root.inset, cell.fold)
            y: (root.vertical ? cell.head + root.between(root.ball + 3, 4, cell.fold) : root.middle - root.glyph / 2) + cell.hop
            more_room: (root.vertical ? 10 : 14) + root.icon_gap
            more.font.family: "Silkscreen"
            more.font.pixelSize: 8

            delegate: AnimatedIcon {
                id: app
                run: icons

                art.opacity: Math.ceil(Math.min(app.present, cell.apps_in) * 4) / 4
                art.visible: app.room > 0.5
            }
        }

        // The "!" balloon of a marked workspace, over the ball's shoulder: half size for a frame, then full. A marked
        // workspace shown on another monitor wears it on its box.
        Rectangle {
            readonly property bool full: ballooning.value >= 1
            visible: cell.attention
            z: 3
            x: ball.x + 9
            y: ball.y - (full ? 8 : 4)
            width: full ? 7 : 5
            height: full ? 9 : 6
            color: Style.pixel_shades[3]
            border.width: 1
            border.color: Style.pixel_shades[0]

            Rectangle {
                visible: parent.full
                x: 3
                y: 2
                width: 1
                height: 3
                color: root.alarm
            }

            Rectangle {
                visible: parent.full
                x: 3
                y: 6
                width: 1
                height: 1
                color: root.alarm
            }
        }
    }
}
