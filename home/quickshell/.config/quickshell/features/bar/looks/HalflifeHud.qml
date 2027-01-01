import QtQuick
import QtQuick.Effects
import qs.theme
import "Switching.js" as Switching

// Half-Life's HEV HUD: square pills on a hairline. Whatever changes flashes bright and decays to its steady level, the
// way the HUD's readouts do; icons come and go like entries of the pickup history.
AnimatedLook {
    id: root

    readonly property int cell_gap: root.small ? 6 : 8
    readonly property int pill_across: root.small ? 20 : 22
    readonly property color readout: root.pill_tokens.bar_workspace_active
    readonly property color warning: Theme.theme_label
    // Longer than the icon takes to slide in, so the pickup tint is seen at full strength once the icon has arrived.
    readonly property int pickup_ms: 640

    function unit(value) {
        return Switching.clamp(value, 0, 1);
    }

    thick: root.pill_across
    glyph: root.small ? 16 : 19
    icon_gap: 6
    cell_ms: 440
    icon_ms: 280
    room_ms: 140
    room_hold: 0.25
    gain_ms: 420

    delegate: AnimatedCell {
        id: cell

        // The 8 px a focused (or shown) workspace is longer by, 0 to 1.
        readonly property real stretch: stretch_progress.value
        readonly property real len: Math.round(Math.max(root.pill_across, icons.length + 12 + 8 * cell.stretch))
        // A workspace that appears: the frame scans in behind a bright edge, then the icons arrive. One that goes fades
        // and drifts off like an expired pickup, then its room closes.
        readonly property real laid: cell.leaving ? root.unit(cell.present / 0.35) : root.unit(cell.present / 0.5)
        readonly property real icons_on: cell.leaving ? 1 : root.unit((cell.present - 0.45) / 0.55)
        readonly property real fade: cell.leaving ? root.unit((cell.present - 0.35) / 0.65) : 1
        readonly property int drift: Math.round(6 * (1 - cell.fade))
        readonly property real flash: cell.focused ? Math.pow(1 - cell.gained, 2) : 0
        // The warning's red phase: held on battery, alternating on AC.
        readonly property bool red: cell.attention && (!blink.item || blink.item.red)

        look: root
        raised: cell.active
        extent: Math.round((cell.len + root.cell_gap) * cell.laid)
        body: root.place(root.cell_gap / 2, 0, cell.len, root.pill_across)

        onRaisedChanged: stretch_progress.run(cell.raised ? 1 : 0, 160)
        Component.onCompleted: stretch_progress.value = cell.raised ? 1 : 0

        Progress {
            id: stretch_progress
            live: root.live
            easing.type: Easing.OutCubic
        }

        Loader {
            id: blink
            active: cell.alert_live
            sourceComponent: Item {
                id: blinker
                property bool red: true

                Timer {
                    running: true
                    interval: 250
                    repeat: true
                    onTriggered: blinker.red = !blinker.red
                }
            }
        }

        // Keeps the pill and its icons inside the room while it opens. Not the cell, whose click area a clip would cut.
        Item {
            id: window
            readonly property int overhang: 4
            x: root.vertical ? -window.overhang : 0
            y: root.vertical ? 0 : -window.overhang
            width: cell.width + (root.vertical ? 2 * window.overhang : 0)
            height: cell.height + (root.vertical ? 0 : 2 * window.overhang)
            clip: cell.present < 1 && !cell.leaving

            Item {
                id: pill
                x: cell.body.x - window.x - (root.vertical ? cell.drift : 0)
                y: cell.body.y - window.y - (root.vertical ? 0 : cell.drift)
                width: cell.body.width
                height: cell.body.height
                opacity: cell.fade

                // The bloom of the flash, past the pill's edge.
                Rectangle {
                    visible: cell.flash > 0
                    anchors.fill: parent
                    anchors.margins: -2
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.alpha(root.pill_tokens.bar_workspace_focused, 0.55 * cell.flash)
                }

                Rectangle {
                    anchors.fill: parent
                    color: cell.attention ? Qt.alpha(cell.red ? root.warning : root.readout, cell.red ? 0.32 : 0.22) : cell.tone({
                        mark: cell.mark,
                        focused: root.pill_tokens.bar_workspace_focused,
                        shown: root.host.shown_color(root.pill_tokens.bar_workspace_active),
                        rest: root.pill_tokens.bar_workspace_idle
                    })
                    border.width: 1
                    border.color: cell.attention ? (cell.red ? root.warning : root.readout) : cell.tone({
                        mark: cell.mark,
                        focused: root.pill_tokens.bar_workspace_focused,
                        rest: root.pill_tokens.bar_workspace_ring
                    })
                }

                Rectangle {
                    anchors.fill: parent
                    color: cell.flash > 0 ? Qt.alpha(Theme.fg_strong, 0.8 * cell.flash) : Qt.alpha(Theme.fg_core, cell.hovered && !cell.active ? 0.1 : 0)
                }
            }
        }

        // Beside the pill, as in it the icons would sit under the cell's click area and drop highlight.
        Item {
            z: 2
            x: window.x + pill.x
            y: window.y + pill.y
            width: pill.width
            height: pill.height
            opacity: pill.opacity

            AnimatedIcons {
                id: icons
                readonly property rect spot: root.place(Math.round((cell.len - icons.length) / 2), Math.round((root.pill_across - root.glyph) / 2), icons.length, root.glyph)
                cell: cell
                x: spot.x
                y: spot.y
                more_room: 18
                more.color: root.readout
                more.font.bold: true

                delegate: AnimatedIcon {
                    id: app
                    run: icons

                    // How far the icon is in.
                    readonly property real in_by: Math.min(app.leaving ? root.unit((app.present - root.room_hold) / (1 - root.room_hold)) : app.present, cell.icons_on)
                    readonly property bool seen: app.in_by > 0 && !app.leaving
                    // The pickup tint: held, then gone.
                    readonly property real hot: app.leaving ? 0 : 1 - root.unit((pickup.value - 0.55) / 0.45)
                    // The HUD colour would not show on the focused fill, which is that colour, so a darker one does.
                    readonly property bool on_fill: cell.focused || cell.shown
                    // In from the far side, out the near one.
                    readonly property real slide: app.leaving ? -(1 - app.in_by) * 6 : (1 - root.unit(app.in_by / 0.45)) * 8

                    onSeenChanged: if (app.seen) pickup.replay(root.pickup_ms)

                    art.visible: app.in_by > 0 && app.room > 0.4
                    art.opacity: (app.leaving ? app.in_by : root.unit(app.in_by / 0.3)) * (cell.focused ? 1 : 0.85)
                    // A new icon slides along the bar, an expiring one drifts across it.
                    art.x: root.vertical === app.leaving ? app.slide : 0
                    art.y: root.vertical === app.leaving ? 0 : app.slide
                    art.layer.enabled: app.hot > 0 && pickup.value < 1
                    art.layer.effect: MultiEffect {
                        colorization: app.hot
                        colorizationColor: app.on_fill ? Qt.darker(root.pill_tokens.bar_workspace_focused, 1.4) : root.pill_tokens.bar_workspace_focused
                        brightness: (app.on_fill ? 0.1 : 0.35) * app.hot
                    }

                    Progress {
                        id: pickup
                        live: root.live
                    }
                }
            }
        }

        // The scan edge leading the frame in.
        Rectangle {
            readonly property real lead: Math.max(0, cell.extent - root.cell_gap / 2 * cell.laid - 2)
            visible: !cell.leaving && cell.present > 0 && cell.present < 0.5
            x: root.vertical ? cell.body.x - 2 : lead
            y: root.vertical ? lead : cell.body.y - 2
            width: root.vertical ? root.pill_across + 4 : 2
            height: root.vertical ? 2 : root.pill_across + 4
            color: root.readout
        }
    }
}
