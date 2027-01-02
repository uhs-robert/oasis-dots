import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.modern.widgets as Modern
import qs.ui.gauges

// The oasis OSD: an icon in a well, the level in light numerals, and the 20-segment meter with a sand sun at the level.
// For voxtype it is the same card, with the elapsed time as the numeral and the mic wave in the meter's row.
ColumnLayout {
    id: root

    property real level: 0
    property int percent: 0
    property bool muted: false
    property string glyph: ""
    property string label: ""
    property string detail: ""
    // Volume shows the default sink's live wave in a slanted level row; off unless peaks_on.
    property bool wave: false
    property var node: null
    property bool peaks_on: false
    // "recording" or "transcribing" on the voxtype card, empty on a level card.
    property string vox_phase: ""
    property string elapsed: ""
    property bool wave_running: false
    // The mic level source for the wave, supplied by the OSD so this widget stays out of features/voice.
    property var sample: null
    property real gain: 1

    readonly property bool vox: root.vox_phase !== ""
    readonly property bool recording: root.vox_phase === "recording"
    readonly property color sand: Theme.theme_secondary
    readonly property int count: 20
    readonly property int lit: Math.round(Math.max(0, Math.min(1, root.level)) * root.count)

    spacing: Style.px(10)

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.px(10)

        CutBox {
            Layout.preferredWidth: Style.px(34)
            Layout.preferredHeight: Style.px(34)
            cut_br: 9
            fill: Qt.alpha(Theme.bg_crust, 0.55)

            Text {
                anchors.centerIn: parent
                text: root.glyph
                color: root.sand
                opacity: root.muted ? 0.5 : 1
                font.family: Theme.font_family
                font.pixelSize: Style.px(18)
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 1

            Text {
                text: root.label
                color: Theme.fg_strong
                font.family: Style.font_family
                font.pixelSize: Style.fs(1)
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: root.detail !== ""
                elide: Text.ElideRight
                text: root.detail
                color: Theme.fg_dim
                font.family: Style.font_family
                font.pixelSize: Style.fs(-3)
            }
        }

        Row {
            Layout.alignment: Qt.AlignBottom
            spacing: 2

            Text {
                id: numeral
                text: root.vox ? root.elapsed : String(root.percent)
                color: root.muted ? Theme.fg_dim : Theme.fg_strong
                font.family: Style.number_font
                font.pixelSize: Style.px(38)
                font.weight: Font.Light
                font.letterSpacing: -1
                font.features: { "tnum": 1 }
            }

            Text {
                anchors.baseline: numeral.baseline
                visible: !root.vox
                text: "%"
                color: Theme.fg_dim
                font.family: Style.number_font
                font.pixelSize: Style.font_size
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Layout.preferredWidth: Style.px(284)
        Layout.preferredHeight: 20
        opacity: root.muted ? 0.4 : 1

        Modern.CapsuleSlider {
            visible: root.wave
            width: parent.width
            height: parent.height
            value: root.level
            muted: root.muted
            interactive: false
            show_readout: false
            node: root.node
            peaks_on: root.peaks_on && root.wave
        }

        Meter {
            id: meter
            visible: !root.wave && !root.vox
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            art_key: "osd"
            segment_count: root.count
            value: root.level
            hot_from: 0.9
        }

        // Loaded only for voxtype, so a level card carries no wave. Live, it stands taller than the meter's row; frozen,
        // it keeps to the row because its glow already spreads past it.
        Loader {
            active: root.vox
            anchors.fill: parent
            anchors.topMargin: root.recording ? -8 : 0
            anchors.bottomMargin: anchors.topMargin
            sourceComponent: Waveform {
                frozen: !root.recording
                running: root.wave_running
                sample: root.sample
                gain: root.gain
            }
        }

        Rectangle {
            visible: !root.wave && !root.vox
            readonly property real at: root.lit > 0 ? root.lit * (meter.segment_width + meter.gap) - meter.gap : 0
            x: at - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            radius: 10
            color: Qt.alpha(root.sand, 0.18)

            Rectangle {
                anchors.centerIn: parent
                width: 12
                height: 12
                radius: 6
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.fg_strong }
                    GradientStop { position: 0.6; color: root.sand }
                }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Layout.topMargin: -6
        Layout.preferredHeight: scale_zero.implicitHeight

        Text {
            id: scale_zero
            text: root.vox ? "" : "0"
            color: Theme.fg_muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-5)
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: !root.vox ? "50" : root.recording ? "live" : ""
            color: Theme.fg_muted
            font: scale_zero.font
        }

        Text {
            anchors.right: parent.right
            text: root.vox ? "" : "100"
            color: Theme.fg_muted
            font: scale_zero.font
        }
    }
}
