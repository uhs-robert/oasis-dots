import QtQuick
import QtQuick.Effects
import qs.theme
import qs.styles.metroid.widgets
import "../../styles/metroid/widgets/Visor.js" as Visor
import "MediaRing.js" as Ring

// The visor view's disc: the round album art in a ring that is the seek position, clicked or dragged to seek. A stream
// with no length leaves the ring unlit and takes no press.
VisorDial {
    id: root

    property var player: null

    readonly property real track_length: MediaState.length_of(root.player)
    readonly property bool has_length: root.track_length > 0
    readonly property real ratio: root.has_length ? Math.max(0, Math.min(1, root.player.position / root.track_length)) : 0
    readonly property bool can_seek: root.has_length && root.player.canSeek && root.player.positionSupported
    readonly property bool art_shown: !!root.player && art.status === Image.Ready

    // The knob's orbit, midway across the ring.
    readonly property real orbit: 53 * root.u

    value: root.ratio
    inner: 48 * root.u
    outer: 58 * root.u
    cells: 48
    from_deg: 0
    to_deg: 360

    Rectangle {
        anchors.centerIn: parent
        width: 84 * root.u
        height: width
        radius: width / 2
        color: root.colors.ink
        visible: !root.art_shown
    }

    // Its own round mask: Style.radius() is 0 under a square corner style.
    Rectangle {
        id: art_mask
        anchors.fill: art
        radius: width / 2
        visible: false
        layer.enabled: true
    }

    Image {
        id: art
        anchors.centerIn: parent
        width: 84 * root.u
        height: width
        visible: false
        source: root.player ? root.player.trackArtUrl : ""
        sourceSize.width: width * 2
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: art
        visible: root.art_shown
        source: art
        maskEnabled: true
        maskSource: art_mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }

    Rectangle {
        anchors.fill: art
        radius: width / 2
        color: "transparent"
        border.width: 1.3
        border.color: root.player ? Qt.alpha(root.colors.title, 0.8) : root.colors.hair
    }

    VisorText {
        anchors.centerIn: parent
        visible: !root.art_shown
        size: 34
        tone: root.player ? "mid" : "hair"
        text: "\u{f075a}"
    }

    Rectangle {
        readonly property real turn: root.ratio * 2 * Math.PI

        visible: root.has_length
        width: (seek_area.over_ring || seek_area.dragging ? 15 : 12) * root.u
        height: width
        radius: width / 2
        x: root.width / 2 + root.orbit * Math.sin(turn) - width / 2
        y: root.height / 2 - root.orbit * Math.cos(turn) - height / 2
        color: root.colors.text
        border.width: 2
        border.color: root.colors.ink
    }

    MouseArea {
        id: seek_area
        anchors.fill: parent
        // Room for the knob, which straddles the ring.
        anchors.margins: -6 * root.u
        hoverEnabled: true
        enabled: root.can_seek

        property bool dragging: false
        // seek_ratio writes to whichever player is active now, so a drag ends once that is no longer this one.
        property var drag_player: null
        property real last: 0
        // Not `position`: its change signal would take the place of MouseArea's positionChanged.
        property real turned: 0
        readonly property bool over_ring: containsMouse && root.on_ring(mouseX - width / 2, mouseY - height / 2)

        onPressed: mouse => {
            const dx = mouse.x - width / 2, dy = mouse.y - height / 2;
            seek_area.dragging = root.on_ring(dx, dy);
            if (!seek_area.dragging) return;
            seek_area.drag_player = MediaState.active;
            const start = Ring.press(dx, dy, root.ratio, root.orbit, 9 * root.u);
            seek_area.last = Ring.ratio_at(dx, dy);
            seek_area.turned = start.position;
            if (start.seek) MediaState.seek_ratio(start.position);
        }
        onPositionChanged: mouse => {
            if (!seek_area.dragging) return;
            if (MediaState.active !== seek_area.drag_player) {
                seek_area.dragging = false;
                return;
            }
            const now = Ring.ratio_at(mouse.x - width / 2, mouse.y - height / 2);
            if (now === seek_area.last) return;
            seek_area.turned = Ring.drag(seek_area.turned, seek_area.last, now);
            seek_area.last = now;
            MediaState.seek_ratio(Math.max(0, Math.min(1, seek_area.turned)));
        }
        onReleased: seek_area.dragging = false
        onCanceled: seek_area.dragging = false
    }

    function on_ring(dx, dy) {
        return Ring.on_ring(dx, dy, root.inner - 6 * root.u, root.outer + 6 * root.u);
    }
}
