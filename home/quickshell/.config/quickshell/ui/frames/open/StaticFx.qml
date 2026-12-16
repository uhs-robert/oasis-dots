import QtQuick
import qs.theme

// GoldenEye's open effect: the pause watch's static over the panel's inner screen, up and down in a quarter of the run each way.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's outline in the area inside `inset` (OpenFx); the noise is masked to it.
    property var frame_outline: []
    // Part of the host contract; this effect draws its own noise and reads no picture.
    property Item source_item: null
    // Part of the host contract: the panel grows upward from a bottom bar. Only a directional effect reads it.
    property bool rises: false

    // Ramp 25 ms, hold 100, ramp 25 of the 150 ms run.
    readonly property real level: Math.min(1, root.progress * 6, (1 - root.progress) * 6)
    // The noise changes every 45 ms of the 150 ms run.
    readonly property int noise_step: Math.floor(root.progress * 150 / 45)

    CornerMask {
        anchors.fill: parent
        anchors.margins: root.inset
        outline: root.frame_outline

        ShaderEffect {
            anchors.fill: parent
            property variant source: blank
            property real level: root.level
            property real tick: root.noise_step
            property real calm: 1
            property real tint_amt: Style.watch_mode === "Theme" ? 1 : 0
            property color tint_col: Style.wk.mid
            fragmentShader: Qt.resolvedUrl("../../../styles/goldeneye/static.frag.qsb")
        }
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
