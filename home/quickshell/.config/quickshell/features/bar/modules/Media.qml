import QtQuick
import Quickshell.Services.Pipewire
import qs.core
import qs.theme
import qs.ui
import qs.features.media
import qs.features.popups
import qs.features.bar

// The one media module: a well with art, play/pause, text and a right side of cava or the track position. Hover opens
// the media popup, a click pins it. The `cava` entry (Cava.qml) is this module too: the right-side setting decides for both.
BarModule {
    id: root
    compact_hidden: well.compact_extra
    module_name: "media"
    chip: false
    wash: false
    hover_popup: true

    // Set by Cava.qml: the `cava` entry is this same module under its old name; it differs only in having no slot on a side bar.
    property bool cava_entry: false
    // Set by Bar.qml in the split island mode, where the strip already draws the cava: overrides everything.
    property string forced_right_side: ""

    readonly property var player: MediaState.active
    readonly property string right_mode: MediaSettings.right_side(root.forced_right_side, PowerSource.on_ac)

    // A side bar keeps its cava as the tail on the clock island, so the cava entry has no slot there; media shows as art and a button.
    shown: MediaSettings.well_shown(!!root.player, root.vertical, root.cava_entry)
    implicitWidth: shown ? well.implicitWidth : 0
    implicitHeight: shown ? well.implicitHeight : 0

    WheelStepper {
        id: volume_stepper
    }

    WheelStepper {
        id: seek_stepper
    }

    PwObjectTracker {
        objects: MediaSettings.scroll_action === "volume_seek" ? [Pipewire.defaultAudioSink].filter(o => o) : []
    }

    readonly property var sink: Pipewire.defaultAudioSink

    readonly property int seek_seconds_per_notch: 5

    function scroll(wheel) {
        const effect = MediaSettings.scroll_effect(wheel.x >= well.right_left);
        if (effect === "seek") {
            const notches = seek_stepper.consume_event(wheel);
            if (notches !== 0) MediaState.seek_by(notches * root.seek_seconds_per_notch);
        } else if (effect === "skip") {
            const notches = volume_stepper.consume_event(wheel);
            if (notches > 0) MediaState.next();
            else if (notches < 0) MediaState.previous();
        } else if (effect === "volume" && root.sink && root.sink.ready && root.sink.audio) {
            const current = Math.round(root.sink.audio.volume * 100);
            const pct = volume_stepper.step_level(wheel, null, current, 0, 100);
            if (pct !== current) root.sink.audio.volume = pct / 100;
        }
    }

    // Under the well's own button, so the button's click wins. Right-click jumps to the Firefox tab behind the track
    // and does nothing for any other player.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) MediaState.toggle();
            else if (mouse.button === Qt.RightButton) {
                if (MediaJumpState.player_is_firefox) MediaJumpState.jump();
            } else root.toggle_popup();
        }
        onWheel: wheel => root.scroll(wheel)
    }

    MediaWell {
        id: well
        vertical: root.vertical
        cell: Math.max(16, Math.min(root.cross - 8, 28))
        width: root.vertical ? implicitWidth : parent.width
        height: root.vertical ? implicitHeight : well.bar_fit_height(root.bar_height)
        anchors.centerIn: parent
        player: root.player
        active: root.shown
        right_mode: root.right_mode
        compact: root.compact
        onToggle_requested: MediaState.toggle()
    }
}
