import QtQuick
import qs.styles.reticle.widgets as Reticle

// The 30-block seek bar of Reticle's player: click or drag to seek the given player, as SeekBar.qml does. A stream with
// no length shows no lit block.
Item {
    id: root

    property var player: null

    readonly property real track_length: MediaState.length_of(root.player)
    readonly property bool has_length: root.track_length > 0
    readonly property real ratio: root.has_length ? Math.max(0, Math.min(1, root.player.position / root.track_length)) : 0

    implicitHeight: bar.implicitHeight

    Reticle.Gauge {
        id: bar
        anchors.left: parent.left
        anchors.right: parent.right
        mode: "blocks"
        blocks: 30
        value: root.ratio
        mark_last: root.has_length
        opacity: root.has_length ? 1 : 0.6
    }

    MouseArea {
        anchors.fill: parent
        enabled: !!root.player && root.player.canSeek && root.player.positionSupported
        onPressed: mouse => MediaState.seek_ratio(mouse.x / width)
        onPositionChanged: mouse => { if (pressed) MediaState.seek_ratio(Math.max(0, Math.min(1, mouse.x / width))); }
    }
}
