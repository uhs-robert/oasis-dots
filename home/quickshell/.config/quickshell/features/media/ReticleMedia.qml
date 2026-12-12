import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs.ui.menu
import qs.theme
import qs.features.audio
import qs.styles.reticle.widgets as Reticle

// Reticle's player body, the memory-card sheet: art beside the track rows, the elapsed and total time over a 30-block seek
// bar, a row of square transport keys and, with two or more players, a chip per player. The popup owns the keys and the
// header strip (player name and state); this is a view over MediaState.
ColumnLayout {
    id: root

    property var player: null
    property var players: []
    property bool has_art: false
    property var fmt_time: s => String(s)

    signal jump()

    spacing: Style.px(14)

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: card.implicitHeight + Style.px(32)
        color: "transparent"
        border.width: 1
        border.color: Style.hairline_dim

        ColumnLayout {
            id: card
            anchors.fill: parent
            anchors.margins: Style.px(16)
            spacing: Style.px(10)

            RowLayout {
                Layout.fillWidth: true
                spacing: Style.px(16)

                AlbumArt {
                    Layout.preferredWidth: Style.px(104)
                    Layout.preferredHeight: Style.px(104)
                    Layout.alignment: Qt.AlignTop
                    corner: 0
                    shadowed: false
                    source: root.player ? root.player.trackArtUrl : ""
                    has_art: root.has_art
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: Style.px(4)

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: root.player ? (root.player.trackTitle || "Unknown title") : "Nothing playing"
                        color: Style.text_fg
                        font.family: Style.title_font_family
                        font.pixelSize: Style.fs(4)
                    }

                    Repeater {
                        model: [
                            { label: "ARTIST", value: root.player ? root.player.trackArtist : "" },
                            { label: "ALBUM", value: root.player ? root.player.trackAlbum : "" }
                        ]

                        RowLayout {
                            id: label_row
                            required property var modelData
                            visible: label_row.modelData.value !== ""
                            Layout.fillWidth: true
                            spacing: Style.px(10)

                            Text {
                                Layout.preferredWidth: Style.px(48)
                                text: label_row.modelData.label
                                color: Style.text_muted
                                font.family: Style.number_font
                                font.pixelSize: Style.fs(-5)
                                font.letterSpacing: 2
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                                text: label_row.modelData.value
                                color: Style.text_fg
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-2)
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }

            RowLayout {
                Layout.fillWidth: true

                Text {
                    visible: seek.has_length
                    text: root.player ? root.fmt_time(root.player.position) : "0:00"
                    color: Style.text_fg
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-3)
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: seek.has_length ? root.fmt_time(seek.track_length) : "LIVE"
                    color: seek.has_length ? Style.text_fg : Style.text_accent
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-3)
                    font.letterSpacing: seek.has_length ? 0 : 2
                }
            }

            ReticleSeekBar {
                id: seek
                Layout.fillWidth: true
                player: root.player
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: Style.px(12)

        Reticle.SquareKey {
            visible: !!root.player && root.player.shuffleSupported
            icon: "\u{f04b3}"
            active: !!root.player && root.player.shuffle
            onActivated: MediaState.toggle_shuffle()
        }

        Reticle.SquareKey {
            icon: "\u{f048}"
            key_enabled: !!root.player && root.player.canGoPrevious
            onActivated: MediaState.previous()
        }

        Reticle.SquareKey {
            main: true
            icon: root.player && root.player.isPlaying ? "\u{f04c}" : "\u{f04b}"
            key_enabled: !!root.player && root.player.canTogglePlaying
            onActivated: MediaState.toggle()
        }

        Reticle.SquareKey {
            icon: "\u{f051}"
            key_enabled: !!root.player && root.player.canGoNext
            onActivated: MediaState.next()
        }

        Reticle.SquareKey {
            visible: !!root.player && root.player.loopSupported
            icon: (!!root.player && root.player.loopState !== MprisLoopState.None) ? "\u{f0456}" : "\u{f0457}"
            active: !!root.player && root.player.loopState !== MprisLoopState.None
            badge: (!!root.player && root.player.loopState === MprisLoopState.Track) ? "1" : ""
            onActivated: MediaState.cycle_loop()
        }

        Reticle.SquareKey {
            visible: MediaJumpState.player_is_firefox
            icon: "\u{f03cc}"
            onActivated: root.jump()
        }
    }

    RowLayout {
        visible: root.players.length > 1
        Layout.alignment: Qt.AlignHCenter
        spacing: Style.px(6)

        Repeater {
            model: root.players

            MenuTab {
                id: player_chip
                required property var modelData

                label: player_chip.modelData.identity || "Player"
                active: player_chip.modelData === root.player
                font_size: Style.fs(-3)
                onClicked: {
                    MediaState.select(player_chip.modelData);
                    ThemeAudio.play("cursor");
                }
            }
        }
    }
}
