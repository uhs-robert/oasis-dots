import QtQuick
import Quickshell.Services.Mpris
import qs.theme
import qs.features.audio
import qs.styles.metroid.widgets
import "../../styles/metroid/widgets/Visor.js" as Visor

// The Media menu's visor view: player tabs, the disc with the track beside it, the spectrum and a plate per key. A view
// over MediaState; the popup keeps the keys.
Column {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property real u: Visor.unit(root.st.font_size)

    property var player: null
    property var players: []
    property var fmt_time: s => String(s)

    signal jump()

    function press(action) {
        ThemeAudio.play("confirm");
        action();
    }

    spacing: 0

    VisorTabs {
        visible: root.players.length > 1
        width: parent.width
        cap: "Tab"
        current: root.players.indexOf(root.player)
        tabs: root.players.map(p => ({ label: (p.identity || "Player").toUpperCase() }))
        onPicked: index => {
            MediaState.select(root.players[index]);
            ThemeAudio.play("cursor");
        }
    }

    Item { visible: root.players.length > 1; width: 1; height: 8 * root.u }

    Item {
        width: parent.width
        height: 120 * root.u

        VisorDisc {
            id: disc
            x: 60 * root.u - width / 2
            y: 60 * root.u - height / 2
            player: root.player
        }

        // The track, to the disc's right.
        Item {
            id: track
            x: 134 * root.u
            width: parent.width - x
            height: parent.height

            VisorText {
                visible: !root.player
                width: parent.width
                size: 17
                baseline_at: 37 * root.u
                elide: Text.ElideRight
                text: "Nothing playing"
            }

            VisorText {
                visible: !root.player
                width: parent.width
                size: 13
                tone: "soft"
                baseline_at: 56 * root.u
                elide: Text.ElideRight
                text: "No player is open"
            }

            VisorText {
                id: status
                visible: !!root.player
                width: parent.width
                size: 12
                tone: "soft"
                tracking: 1
                baseline_at: 14 * root.u
                elide: Text.ElideRight
                // The state stays whole; a long player name is what gives way.
                readonly property string state_text: " · " + (root.player?.isPlaying ? "PLAYING" : "PAUSED")
                text: name_metrics.elidedText((root.player?.identity || "Player").toUpperCase(), Qt.ElideRight, width - name_metrics.advanceWidth(state_text) - 2) + state_text

                FontMetrics {
                    id: name_metrics
                    font: status.font
                }
            }

            VisorText {
                visible: !!root.player
                width: parent.width
                size: 17
                baseline_at: 37 * root.u
                elide: Text.ElideRight
                text: root.player?.trackTitle || "Unknown title"
            }

            VisorText {
                visible: !!root.player
                width: parent.width
                size: 13
                tone: "mid"
                baseline_at: 56 * root.u
                elide: Text.ElideRight
                text: root.player?.trackArtist ?? ""
            }

            VisorText {
                visible: !!root.player
                width: parent.width
                size: 12
                tone: "soft"
                baseline_at: 73 * root.u
                elide: Text.ElideRight
                text: root.player?.trackAlbum ?? ""
            }

            Rectangle {
                visible: !!root.player && !disc.has_length
                y: 84 * root.u
                width: 46 * root.u
                height: 18 * root.u
                color: "transparent"
                border.width: 1.2
                border.color: Visor.colors(root.st.pal).mid

                VisorText {
                    // The tracking after the last letter would push the word left of centre.
                    x: (parent.width - width + font.letterSpacing) / 2
                    size: 12
                    tracking: 2
                    baseline_at: 13 * root.u
                    text: "LIVE"
                }
            }

            VisorText {
                visible: !!root.player && !disc.has_length
                x: 56 * root.u
                width: parent.width - x
                size: 12
                tone: "soft"
                baseline_at: 97 * root.u
                elide: Text.ElideRight
                text: "no position"
            }

            VisorText {
                id: elapsed
                visible: disc.has_length
                size: 19
                digits: true
                weight: 500
                baseline_at: 97 * root.u
                text: disc.has_length ? root.fmt_time(root.player.position) : ""
            }

            VisorText {
                visible: disc.has_length
                x: Math.max(56 * root.u, elapsed.width + 8 * root.u)
                size: 12.5
                tone: "soft"
                baseline_at: 97 * root.u
                text: "/ " + root.fmt_time(disc.track_length)
            }

            Row {
                visible: disc.has_length
                y: 113 * root.u - height / 2
                spacing: 3 * root.u
                opacity: disc.can_seek ? 1 : 0.38

                VisorKey { key: "h" }
                VisorKey { key: "l" }
            }

            VisorText {
                visible: disc.has_length
                x: 44 * root.u
                size: 12
                tone: "mid"
                baseline_at: 117 * root.u
                opacity: disc.can_seek ? 1 : 0.38
                text: "SEEK 5 s"
            }
        }
    }

    Item { width: 1; height: 6 * root.u }

    VisorSpectrum {
        width: parent.width
    }

    Item { width: 1; height: 8 * root.u }

    Row {
        id: transport
        spacing: 4 * root.u
        // Play is half again as wide as the two beside it.
        readonly property real part: (root.width - 2 * spacing) / 3.5

        VisorButton {
            width: transport.part
            keys: ["H"]
            label: "PREV"
            dim: !root.player?.canGoPrevious
            onActivated: root.press(() => MediaState.previous())
        }

        VisorButton {
            width: transport.part * 1.5
            keys: ["Space"]
            label: root.player?.isPlaying ? "PAUSE" : "PLAY"
            strong: true
            dim: !root.player?.canTogglePlaying
            onActivated: root.press(() => MediaState.toggle())
        }

        VisorButton {
            width: transport.part
            keys: ["L"]
            label: "NEXT"
            dim: !root.player?.canGoNext
            onActivated: root.press(() => MediaState.next())
        }
    }

    Item { visible: toggles.visible; width: 1; height: 6 * root.u }

    Row {
        id: toggles
        visible: !!root.player
        spacing: 4 * root.u

        readonly property bool shuffles: !!root.player?.shuffleSupported
        readonly property bool loops: !!root.player?.loopSupported
        // Shuffle's longer word gets a wider plate; whatever is offered fills the row.
        readonly property real part: (root.width - spacing * ((shuffles ? 1 : 0) + (loops ? 1 : 0))) / ((shuffles ? 1.2 : 0) + (loops ? 1 : 0) + 1)

        VisorButton {
            visible: toggles.shuffles
            width: toggles.part * 1.2
            keys: ["s"]
            label: "SHUFFLE"
            toggle: root.player?.shuffle ? "on" : "off"
            onActivated: root.press(() => MediaState.toggle_shuffle())
        }

        VisorButton {
            visible: toggles.loops
            width: toggles.part
            keys: ["r"]
            label: root.player?.loopState === MprisLoopState.Track ? "LOOP 1" : "LOOP"
            toggle: toggles.loops && root.player.loopState !== MprisLoopState.None ? "on" : "off"
            onActivated: root.press(() => MediaState.cycle_loop())
        }

        VisorButton {
            width: toggles.part
            keys: ["n"]
            label: "TO TAB"
            onActivated: root.jump()
        }
    }
}
