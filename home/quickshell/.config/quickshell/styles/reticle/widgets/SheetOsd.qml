import QtQuick
import QtQuick.Layouts
import qs.core
import qs.theme

// Reticle's OSD card, the sheet memory card: a boxed glyph, a big readout and its label, then 15 blocks over a scale row.
// One card serves volume, brightness and voice. Transcribing sweeps a lit run across the blocks. A voice recording
// (`wave`) is board variant B instead: a bare mic, the elapsed time, a note on the right and the mic's columns below.
ColumnLayout {
    id: root

    property real level: 0
    property bool muted: false
    // The big readout: "52%", "MUTE" or the elapsed time.
    property string number: ""
    // The line under the readout.
    property string label: ""
    // The scale row's middle text, and the chip that replaces it ("MAX", "MUTED").
    property string centre_label: ""
    property string chip: ""
    // The glyph box's content, a BarIcon the OSD supplies: this widget sits below features/bar.
    property Component icon: null
    // The accent tint of lit blocks and the glyph, or the warning tint.
    property bool warm: false
    // Variant B's recording layout in place of the card body.
    property bool wave: false
    // The note at the right of the recording row.
    property string wave_label: ""
    // The waveform source, supplied by the OSD so this widget stays out of features/voice.
    property var sample: n => new Array(n).fill(0)
    property real gain: 1
    property bool wave_running: false
    // The sweep over the blocks: the OSD says when the card is shown and it is transcribing.
    property bool sweep: false

    readonly property color tone: root.warm ? Theme.warning : Style.text_accent
    readonly property color edge: root.muted ? Theme.theme_label : Qt.alpha(Theme.fg_strong, 0.4)
    readonly property int block_height: Style.px(16)
    readonly property int scale_height: Style.px(14)
    readonly property int sheet_width: 15 * root.block_height + 14 * Math.round(Style.px(2))

    spacing: Style.px(10)
    implicitWidth: root.sheet_width

    RowLayout {
        visible: !root.wave
        Layout.fillWidth: true
        spacing: Style.px(12)

        Rectangle {
            Layout.preferredWidth: Style.px(52)
            Layout.preferredHeight: Style.px(52)
            color: "transparent"
            border.width: 1
            border.color: root.edge

            Loader {
                anchors.centerIn: parent
                sourceComponent: root.icon
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 0

            Text {
                text: root.number
                color: root.muted ? Style.text_muted : root.warm ? Theme.warning : Style.text_fg
                font.family: Style.number_font
                font.pixelSize: Style.px(42)
                font.features: { "tnum": 1 }
            }

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.label.toUpperCase()
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: 2
            }
        }
    }

    Item {
        id: meter_slot
        visible: !root.wave
        Layout.preferredWidth: root.sheet_width
        Layout.preferredHeight: root.block_height + Style.px(4) + root.scale_height

        Gauge {
            id: blocks
            width: root.sheet_width
            height: root.block_height
            mode: "blocks"
            value: root.sweep ? 0 : root.level
            accent: root.tone
            opacity: root.muted ? 0.35 : 1

            // The sweep head and its trail ride over the empty cells of the gauge beneath.
            Repeater {
                model: root.sweep ? blocks.blocks : 0

                Rectangle {
                    required property int index
                    readonly property real glow: Math.max(0, 1 - Math.abs(index - sweep_anim.pos) / 3)

                    x: index * (root.block_height + blocks.gap)
                    width: root.block_height
                    height: root.block_height
                    visible: glow > 0
                    color: Qt.alpha(root.tone, 0.75 * glow)
                    border.width: 1
                    border.color: Qt.alpha(Qt.lighter(root.tone, 1.3), glow)
                }
            }
        }

        // Holds the head position. Stopped, whether the OSD hid or the machine is on battery, the head rests mid-row.
        QtObject {
            id: sweep_anim
            property real pos: 7

            property var runner: SequentialAnimation {
                running: root.sweep && PowerSource.on_ac
                loops: Animation.Infinite
                onRunningChanged: if (!running) sweep_anim.pos = 7

                NumberAnimation { target: sweep_anim; property: "pos"; from: 0; to: 14; duration: 900; easing.type: Easing.InOutSine }
                NumberAnimation { target: sweep_anim; property: "pos"; from: 14; to: 0; duration: 900; easing.type: Easing.InOutSine }
            }
        }

        Item {
            y: root.block_height + Style.px(4)
            width: parent.width
            height: root.scale_height

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "0"
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "100"
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
            }

            Text {
                visible: root.chip === ""
                anchors.centerIn: parent
                text: root.centre_label.toUpperCase()
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: 2
            }

            Rectangle {
                visible: root.chip !== ""
                anchors.centerIn: parent
                width: chip_text.implicitWidth + Style.px(14)
                height: parent.height
                color: "transparent"
                border.width: 1
                border.color: root.muted ? Theme.theme_label : root.tone

                Text {
                    id: chip_text
                    anchors.centerIn: parent
                    text: root.chip
                    color: root.muted ? Theme.theme_label : root.tone
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-5)
                    font.letterSpacing: 1
                }
            }
        }
    }

    RowLayout {
        visible: root.wave
        Layout.fillWidth: true
        spacing: Style.px(12)

        Loader { sourceComponent: root.icon }

        Text {
            text: root.number
            color: Style.text_fg
            font.family: Style.number_font
            font.pixelSize: Style.px(40)
            font.features: { "tnum": 1 }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: root.wave_label.toUpperCase()
            color: Style.text_muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-4)
            font.letterSpacing: 2
        }
    }

    WaveColumns {
        visible: root.wave
        Layout.fillWidth: true
        Layout.topMargin: Style.px(4)
        Layout.preferredHeight: Style.px(44)
        running: root.wave_running && root.wave
        sample: root.sample
        gain: root.gain
        tint: root.tone
    }
}
