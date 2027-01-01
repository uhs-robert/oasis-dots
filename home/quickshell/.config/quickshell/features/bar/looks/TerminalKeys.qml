import QtQuick
import qs.theme

// Terminal's keys: each workspace is a bracketed key on the character grid, the focused one in reverse video. A switch
// closes the brackets in on the new key while the old block fades like phosphor; nothing scrolls or blinks. Widths
// change only by whole character cells.
AnimatedLook {
    id: root

    // One character cell. An icon takes two along a row, one line down a column.
    readonly property int cw: Math.ceil(metrics.advanceWidth("["))
    readonly property int icon_cell: root.vertical ? 20 : Math.max(root.glyph + 2, 2 * root.cw)
    // The room one bracket takes along the bar, and the blank cell before each key.
    readonly property int edge: root.vertical ? 10 : root.cw
    readonly property int gap: root.vertical ? 6 : root.cw
    // A column has no blank cell beside a key, so an alerted one makes room above itself for its "!".
    readonly property int alert_gap: 16
    readonly property int key_depth: Math.min(24, root.thick)
    readonly property color ink: Qt.alpha(Style.bar_fg, 0.8)
    readonly property color paper: Theme.bg_core
    readonly property color bell: Theme.theme_label

    thick: root.vertical ? root.column_width : root.row_height
    glyph: root.compact ? 14 : 16
    icon_gap: root.icon_cell - root.glyph
    cell_ms: 380
    icon_ms: 120
    // The row makes room at once and gives it up when the icon has fed out.
    room_ms: 0
    room_hold: 0

    FontMetrics {
        id: metrics
        font.family: Style.bar_font_family
        font.pixelSize: Style.bar_font_size
        font.bold: true
    }

    component Glyph: Text {
        font.family: Style.bar_font_family
        font.pixelSize: Style.bar_font_size
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    delegate: AnimatedCell {
        id: cell

        readonly property int before: root.vertical && cell.attention ? root.alert_gap : root.gap
        readonly property int run: icons.length > 0 ? Math.round(icons.length) + root.icon_gap : 0
        // The key's length along the bar, and how much of it has been printed yet, in whole cells.
        readonly property int full: 2 * root.edge + Math.max(root.vertical ? 12 : root.cw, cell.run)
        readonly property int cells: Math.max(1, Math.round((cell.full + cell.before) / root.edge))
        readonly property int printed: cell.present >= 1 ? cell.full + cell.before : Math.min(cell.full + cell.before, Math.ceil(cell.present * cell.cells) * root.edge)
        // How strongly a key that lost the focus still glows, and how far out the brackets of the new one stand.
        property real glow: 0
        property real spread: 0
        property bool ringing: false
        // Shown elsewhere holds its block; otherwise it is the focus, or what is left of it.
        readonly property real lit: cell.focused || cell.shown ? 1 : cell.glow
        readonly property color block: cell.tone({ mark: cell.mark, focused: Style.bar_workspace_focused, shown: Style.bar_workspace_active, rest: Style.bar_workspace_focused })
        readonly property color plain_ink: cell.tone({ attention: root.bell, empty: Theme.fg_muted, rest: root.ink })

        look: root
        extent: cell.printed
        body: root.place(cell.before, (root.thick - root.key_depth) / 2, cell.full, root.key_depth)

        onFocusedChanged: {
            lit_up.stop();
            lit_down.stop();
            cell.spread = 0;
            cell.glow = 0;
            if (!root.live) return;
            if (cell.focused) lit_up.start();
            else lit_down.start();
        }
        Component.onCompleted: if (cell.focused && root.live) lit_up.start()

        Connections {
            target: root
            function onLiveChanged() {
                if (root.live) return;
                lit_up.complete();
                lit_down.complete();
            }
        }

        NumberAnimation {
            id: lit_up
            target: cell
            property: "spread"
            from: 3
            to: 0
            duration: 160
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            id: lit_down
            target: cell
            property: "glow"
            from: 0.7
            to: 0
            duration: 280
            easing.type: Easing.OutQuad
        }

        // The bell: two flashes, then quiet.
        Loader {
            active: cell.alert_live
            onActiveChanged: if (!active) cell.ringing = false
            sourceComponent: Item {
                SequentialAnimation {
                    running: true
                    loops: Animation.Infinite
                    PropertyAction { target: cell; property: "ringing"; value: true }
                    PauseAnimation { duration: 80 }
                    PropertyAction { target: cell; property: "ringing"; value: false }
                    PauseAnimation { duration: 80 }
                    PropertyAction { target: cell; property: "ringing"; value: true }
                    PauseAnimation { duration: 80 }
                    PropertyAction { target: cell; property: "ringing"; value: false }
                    PauseAnimation { duration: 1000 }
                }
            }
        }

        // The two brackets of the key, in one ink.
        component Brackets: Item {
            id: pair
            property color ink: root.ink
            // Pixels each bracket stands outside its place.
            property int out: 0
            anchors.fill: parent

            Glyph {
                text: "["
                color: pair.ink
                rotation: root.vertical ? 90 : 0
                x: root.vertical ? (pair.width - width) / 2 : -pair.out
                y: root.vertical ? (root.edge - height) / 2 + 2 - pair.out : 0
                width: root.cw
                height: root.vertical ? Math.ceil(metrics.height) : pair.height
            }

            Glyph {
                text: "]"
                color: pair.ink
                rotation: root.vertical ? 90 : 0
                x: root.vertical ? (pair.width - width) / 2 : pair.width - root.cw + pair.out
                y: root.vertical ? pair.height - root.edge + (root.edge - height) / 2 - 2 + pair.out : 0
                width: root.cw
                height: root.vertical ? Math.ceil(metrics.height) : pair.height
            }
        }

        // The still mark, in the blank cell before the key.
        Glyph {
            visible: cell.attention && cell.present >= 1
            text: "!"
            color: root.bell
            x: 0
            y: root.vertical ? 0 : (root.thick - height) / 2
            width: root.vertical ? root.thick : root.gap
            height: root.vertical ? cell.before : root.key_depth
        }

        // Prints the key a cell at a time. Not the cell itself, whose click area a clip would cut.
        Item {
            readonly property int overhang: 4
            x: root.vertical ? 0 : -overhang
            y: root.vertical ? -overhang : 0
            width: root.vertical ? cell.width : cell.width + overhang
            height: root.vertical ? cell.height + overhang : cell.height
            clip: cell.present < 1

            Item {
                id: key
                x: cell.body.x - parent.x
                y: cell.body.y - parent.y
                width: cell.body.width
                height: cell.body.height

                Rectangle {
                    anchors.fill: parent
                    visible: cell.lit > 0
                    color: cell.block
                    opacity: cell.lit
                }

                Rectangle {
                    anchors.fill: parent
                    visible: cell.hovered && !cell.focused
                    color: Qt.alpha(Theme.fg_core, 0.1)
                }

                Brackets {
                    ink: cell.lit >= 0.5 ? root.paper : cell.plain_ink
                    out: Math.round(cell.spread)
                }

                // The bell's flash, under the apps so they stay readable.
                Rectangle {
                    visible: cell.ringing
                    anchors.fill: parent
                    color: root.bell
                    Brackets { ink: root.paper }
                }
            }
        }

        AnimatedIcons {
            id: icons

            // The key the apps stand in, which a window's icon feeds into from below and out of at the top.
            parent: feed
            cell: cell
            x: root.vertical ? Math.round((feed.width - root.glyph) / 2) : root.edge
            y: root.vertical ? root.edge : Math.round((feed.height - root.glyph) / 2)
            more_room: root.vertical ? 18 : root.icon_cell
            more_ms: 0
            more.color: cell.lit >= 0.5 ? root.paper : cell.plain_ink
            more.font.pixelSize: root.vertical ? 12 : Style.bar_font_size
            more.font.bold: true

            delegate: AnimatedIcon {
                id: app
                run: icons

                // Whether its cell and the closing bracket's are printed yet.
                readonly property bool printed: cell.present >= 1 || app.start + root.icon_cell + 2 * root.edge + cell.before <= cell.printed
                // In from below and out the top, in line steps.
                readonly property int shift: app.leaving && !cell.leaving ? (app.present > 0.67 ? -6 : app.present > 0.34 ? -14 : -24) : !app.arriving ? 0 : app.present < 0.34 ? 14 : app.present < 0.67 ? 6 : 0

                art.visible: app.printed
                art.x: root.vertical ? 0 : Math.round((root.icon_cell - root.glyph) / 2)
                art.y: (root.vertical ? Math.round((root.icon_cell - root.glyph) / 2) : 0) + app.shift
                icon.icon_opacity: cell.focused || cell.active ? 1 : 0.8
            }
        }

        Item {
            id: feed
            z: 2
            x: cell.body.x
            y: cell.body.y
            width: cell.body.width
            height: cell.body.height
            clip: true
        }
    }
}
