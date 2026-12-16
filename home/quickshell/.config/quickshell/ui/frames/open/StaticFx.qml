import QtQuick
import qs.theme

// GoldenEye's open effect: the pause watch's static over the panel's inner screen, up and down in a quarter of the run each way.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; this effect draws its own noise and reads no picture.
    property Item source_item: null
    // Part of the host contract: the panel grows upward from a bottom bar. Only a directional effect reads it.
    property bool rises: false
    // Part of the host contract (an octagon frame's corner cut and square corners); this effect does not read them.
    property real cut: 0
    property var square: null

    // Ramp 25 ms, hold 100, ramp 25 of the 150 ms run.
    readonly property real level: Math.min(1, root.progress * 6, (1 - root.progress) * 6)
    // The noise changes every 45 ms of the 150 ms run.
    readonly property int noise_step: Math.floor(root.progress * 150 / 45)

    ShaderEffect {
        anchors.fill: parent
        anchors.margins: root.inset
        property variant source: blank
        property real level: root.level
        property real tick: root.noise_step
        property real calm: 1
        property real tint_amt: Style.watch_mode === "Theme" ? 1 : 0
        property color tint_col: Style.wk.mid
        fragmentShader: Qt.resolvedUrl("../../../styles/goldeneye/static.frag.qsb")
    }

    // The shader needs a source texture; the static is drawn over whatever lies behind it, so the source is blank.
    ShaderEffectSource {
        id: blank
        sourceItem: blank_item
        visible: false
    }

    Item {
        id: blank_item
        width: 1
        height: 1
        visible: false
    }
}
