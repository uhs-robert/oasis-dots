import QtQuick
import qs.theme
import qs.ui.grid

// The game's damage readout as the on-screen display: a label and large digits over the Volume popup's gauge, health
// filling first and then armor. A recording on mains power shows the live microphone level on the same gauge.
Item {
    id: root

    property string kind: "volume"
    // Unclamped, so volume above 100% reads as boost.
    property real level: 0
    property bool muted: false
    // "recording" or "transcribing" in place of a level, else empty.
    property string vox_phase: ""
    property string elapsed: ""
    property string session: ""
    // A recording is on screen; with mains power, the only time the microphone is sampled.
    property bool live: false
    // The microphone's recent peaks (n buckets, newest last) and their gain, from the host so this widget stays out of features/voice.
    required property var sample
    required property real gain

    readonly property bool vox: root.vox_phase !== ""
    readonly property bool recording: root.vox_phase === "recording"
    readonly property bool boosted: !root.vox && root.level > 1.0001
    readonly property bool silenced: !root.vox && root.muted
    // Kept after recording ends, so transcribing shows the gauge frozen where it stopped.
    property real mic_level: 0
    // Mains power, from the host. Off it the microphone is not sampled, unlike for the waveforms, and the gauge empties and
    // dims so that no old level passes for a reading.
    required property bool on_ac
    onOn_acChanged: if (!root.on_ac) root.mic_level = 0
    onRecordingChanged: if (root.recording) root.mic_level = 0
    readonly property color ink: root.vox ? (root.recording ? Style.wk.lit : Style.pal.warning) : root.silenced ? Style.wk.soft : root.boosted ? Style.pal.error : Style.wk.lit
    readonly property string stamp: root.vox ? "" : root.silenced ? "MUTE" : root.boosted ? "BOOST" : Math.round(root.level * 100) >= 100 ? "MAX" : ""

    readonly property int stamp_padding: 10
    // Room for the widest stamp on both sides of three centred digits, whether or not one shows, so the width never
    // changes with the level or mute. Larger text and pixel number fonts need more than the usual width.
    implicitWidth: Math.max(Style.px(182), Math.ceil(widest_number.advanceWidth + 2 * (widest_stamp.advanceWidth + root.stamp_padding + Style.px(3))))
    implicitHeight: column.implicitHeight

    Timer {
        interval: 60
        repeat: true
        triggeredOnStart: true
        running: root.live && root.on_ac
        // The last half second of 24 buckets, so the gauge holds through the gaps between words.
        onTriggered: root.mic_level = Math.min(1, Math.max.apply(null, root.sample(24).slice(-4)) * root.gain)
    }

    TextMetrics {
        id: widest_number
        font: digits.font
        text: "000"
    }

    TextMetrics {
        id: widest_stamp
        font: stamp_text.font
        text: "BOOST"
    }

    Column {
        id: column
        width: root.width
        spacing: Style.px(5)

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: !root.vox ? (root.kind === "brightness" ? "LIGHT" : "VOLUME")
                : (root.recording ? "REC" : "WORKING") + (root.session !== "" ? " / " + root.session.toUpperCase() : "")
            color: !root.vox ? Style.text_muted : root.recording ? Style.pal.error : Style.pal.warning
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-3)
            font.letterSpacing: 2
        }

        Item {
            width: parent.width
            height: digits.implicitHeight

            Text {
                id: digits
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.vox ? root.elapsed : Math.round(root.level * 100)
                color: root.ink
                font.family: Style.number_font
                font.pixelSize: Style.px(32)
            }

            // Beside the digits rather than in a row with them, so they stay centred whether or not it shows.
            Rectangle {
                visible: root.stamp !== ""
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: stamp_text.implicitWidth + root.stamp_padding
                height: stamp_text.implicitHeight + 2
                color: "transparent"
                border.width: 1
                border.color: stamp_text.color

                Text {
                    id: stamp_text
                    anchors.centerIn: parent
                    text: root.stamp
                    color: root.silenced || root.boosted ? Style.pal.error : Style.text_muted
                    font.family: Style.grid_label_font
                    font.pixelSize: Style.fs(-5)
                    font.letterSpacing: 2
                }
            }
        }

        GridGauge {
            width: parent.width
            mode: "blocks"
            blocks: 10
            value: root.vox ? root.mic_level : Math.min(1, root.level)
            hot: root.boosted
            // The Volume popup's muted dim.
            opacity: root.silenced || (root.vox && !(root.recording && root.on_ac)) ? 0.35 : 1
        }
    }
}
