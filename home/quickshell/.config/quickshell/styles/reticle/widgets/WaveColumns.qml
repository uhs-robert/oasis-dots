import QtQuick
import qs.theme

// Recent mic levels, newest on the right, as hairline columns mirrored on a centre line (Reticle's voice OSD).
// Same contract as ui/gauges/Waveform.qml, which draws a line wave for the other styles and stays unchanged.
Item {
    id: root

    // Calls sample only while true.
    property bool running: false
    // Where the levels come from (n buckets, each 0..1) and their gain, supplied by the host so this widget stays out of features/voice.
    required property var sample
    required property real gain
    property color tint: Style.text_accent

    readonly property int column_count: 40
    readonly property int gap: Math.round(Style.px(2))
    // Fractional pitch, so the columns span the whole width whatever the rounding.
    readonly property real pitch: (root.width + root.gap) / root.column_count
    property var wave_levels: []
    property double last_tick: 0

    // Like ui/gauges/Waveform.qml, the sampling is not gated on battery: the recording card needs a live wave to be of use.
    // After voxtype's own renderer, as Waveform does: levels rise fast and fall slowly.
    function approach(current, target, stiffness, dt) {
        return current + (target - current) * (1 - Math.exp(-stiffness * dt));
    }

    function tick() {
        const now = Date.now();
        const dt = root.last_tick > 0 ? Math.min(0.05, Math.max(0.001, (now - root.last_tick) / 1000)) : 0.033;
        root.last_tick = now;
        const n = root.column_count;
        const targets = root.sample(n);
        const next = root.wave_levels.length === n ? root.wave_levels.slice() : new Array(n).fill(0);
        for (let i = 0; i < n; i++) next[i] = root.approach(next[i], targets[i], targets[i] > next[i] ? 30 : 14, dt);
        root.wave_levels = next;
    }

    Timer {
        interval: 33
        repeat: true
        running: root.running
        triggeredOnStart: true
        onTriggered: root.tick()
        onRunningChanged: if (!running) {
            root.last_tick = 0;
            root.wave_levels = [];
        }
    }

    // 3-tap neighbour smoothing, then gain, with a floor so a silent column still draws a dash.
    readonly property var envelope: {
        const n = root.column_count;
        const src = root.wave_levels;
        const out = new Array(n);
        for (let i = 0; i < n; i++) {
            const left = src.length === n ? src[Math.max(0, i - 1)] : 0;
            const mid = src.length === n ? src[i] : 0;
            const right = src.length === n ? src[Math.min(n - 1, i + 1)] : 0;
            out[i] = Math.max(0.04, Math.min(1, (left * 0.25 + mid * 0.5 + right * 0.25) * root.gain));
        }
        return out;
    }

    Repeater {
        model: root.column_count

        Rectangle {
            required property int index
            readonly property real level: root.envelope[index]

            x: Math.round(index * root.pitch)
            width: Math.max(2, Math.round((index + 1) * root.pitch) - x - root.gap)
            height: Math.max(2, Math.round(root.height * level))
            y: Math.round((root.height - height) / 2)
            color: Qt.alpha(root.tint, 0.55)
            border.width: 1
            border.color: Qt.alpha(root.tint, 0.9)
        }
    }
}
