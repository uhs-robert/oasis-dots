import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import qs.core
import qs.ui
import qs.ui.menu
import qs.theme
import qs.styles.snes.popups as Snes
import qs.styles.ps1.widgets as Ps1
import qs.styles.ps2.widgets as Ps2
import qs.styles.modern.widgets as Modern
import qs.styles.goldeneye.widgets as Goldeneye
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio

Popup {
    id: root

    popup_name: "volume"

    WheelStepper {
        id: stepper
    }
    preferred_width: root.reticle_layout ? 520 : 320
    footer_hint: "j/k move · gg/G first/last · 1-9 device · h/l adjust · m mute · M mic · Enter default · q close"
    footer_override: root.reticle_layout ? "j/k move · h/l level · 1-9 device · m mute · M mic · Enter default · / search · q close" : ""
    title_value: root.reticle_layout ? root.streams.length + (root.streams.length === 1 ? " APP" : " APPS") : ""
    title_status: root.reticle_layout || root.st.title_status
    readonly property bool reticle_layout: Style.popup_layout === "reticle"
    // The list fits its rows and only scrolls past most of the screen height.
    readonly property real max_list_height: (root.screen ? root.screen.height : 1080) * 0.6
    body_height: content.implicitHeight + 24
    jumps_enabled: true
    cursor_state: root.selected

    readonly property var output_devices: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    readonly property var input_devices: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio)
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.name !== ThemeAudio.fx_node_name)

    // Reticle lists the two level rows first, as its tiles, so j/k walks the sheet top to bottom.
    readonly property var rows: {
        const list = [];
        if (root.reticle_layout) {
            if (Pipewire.defaultAudioSink) list.push({ type: "sink_slider", node: Pipewire.defaultAudioSink });
            if (Pipewire.defaultAudioSource) list.push({ type: "source_slider", node: Pipewire.defaultAudioSource });
            for (const d of output_devices) list.push({ type: "sink_device", node: d });
            for (const d of input_devices) list.push({ type: "source_device", node: d });
            for (const s of streams) list.push({ type: "stream", node: s });
            return list;
        }
        for (const d of output_devices) list.push({ type: "sink_device", node: d });
        if (Pipewire.defaultAudioSink) list.push({ type: "sink_slider", node: Pipewire.defaultAudioSink });
        for (const d of input_devices) list.push({ type: "source_device", node: d });
        if (Pipewire.defaultAudioSource) list.push({ type: "source_slider", node: Pipewire.defaultAudioSource });
        for (const s of streams) list.push({ type: "stream", node: s });
        return list;
    }

    // Row indices of the device rows, in the order their 1-9 keys pick them.
    readonly property var device_indices: root.rows.map((r, i) => root.is_slider_row(r.type) ? -1 : i).filter(i => i >= 0)

    function row_key(index) {
        const row = root.rows[index];
        if (!row) return "";
        if (row.type === "sink_slider") return "m";
        if (row.type === "source_slider") return "M";
        const n = root.device_indices.indexOf(index);
        return n >= 0 && n < 9 ? String(n + 1) : "";
    }

    function row_label(row) {
        if (!row.node) return "";
        if (row.type === "stream") return row.node.properties["application.name"] || row.node.name;
        return row.node.description || row.node.name;
    }

    search_enabled: true
    search_rows: root.rows.map(r => r.type === "sink_slider" || r.type === "source_slider" ? "" : root.row_label(r))
    search_cursor: root.selected
    onSearch_select: index => root.select_row(index)

    function select_row(index) {
        root.selected = index;
        rows_list.positionViewAtIndex(index, ListView.Contain);
        if (reticle_body.item) reticle_body.item.reveal(index);
    }

    function section_of(type) {
        if (type === "sink_device" || type === "sink_slider") return "Output";
        if (type === "source_device" || type === "source_slider") return "Input";
        return "Apps";
    }

    function is_slider_row(type) {
        return type !== "sink_device" && type !== "source_device";
    }

    // The PS1 CD Player: devices and streams as numbered tracks, levels as its VU meter.
    readonly property bool cd: root.st.console_views === "ps1"
    readonly property bool capsules: ["capsule", "slant", "visor"].indexOf(root.st.level_layout) >= 0
    // Live peaks cost a PipeWire stream per row, so they only run while the popup is open on AC power.
    readonly property bool peaks_on: root.capsules && root.is_open && root.visible && PowerSource.on_ac

    function track_number(index) {
        const row = root.rows[index];
        if (!row) return 0;
        if (row.type === "stream") return root.device_indices.length + root.streams.indexOf(row.node) + 1;
        return root.device_indices.indexOf(index) + 1;
    }

    function channel_levels(node) {
        const a = node && node.audio;
        if (!a) return [0];
        return a.volumes && a.volumes.length >= 2 ? [a.volumes[0], a.volumes[1]] : [a.volume];
    }

    property int selected: 0
    onRowsChanged: if (selected >= rows.length) selected = Math.max(0, rows.length - 1);

    readonly property bool is_open: Popups.open_name === "volume"
    onIs_openChanged: if (is_open) selected = 0
    onJump_first: root.select_row(0)
    onJump_last: root.select_row(Math.max(0, root.rows.length - 1))

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource].filter(o => o).concat(root.streams)
    }

    function adjust(node, delta) {
        if (!node || !node.ready || !node.audio) return;
        node.audio.volume = Math.max(0, Math.min(1, node.audio.volume + delta));
    }

    function adjust_snap(node, direction) {
        if (!node || !node.ready || !node.audio) return;
        const current = Math.round(node.audio.volume * 100);
        const pct = stepper.snap(current, direction, 0, 100);
        node.audio.volume = pct / 100;
        return pct !== current;
    }

    // The wheel steps a level row like h/l, one snap step per notch.
    function wheel_adjust(node, wheel) {
        if (!node || !node.ready || !node.audio) return;
        const current = Math.round(node.audio.volume * 100);
        const pct = stepper.step_level(wheel, node, current, 0, 100);
        if (pct !== current) node.audio.volume = pct / 100;
    }

    function toggle_mute(node) {
        ThemeAudio.play("confirm");
        if (!node || !node.audio) return;
        node.audio.muted = !node.audio.muted;
    }

    function set_default(row) {
        ThemeAudio.play("confirm");
        if (row.type === "sink_device") Pipewire.preferredDefaultAudioSink = row.node;
        else if (row.type === "source_device") Pipewire.preferredDefaultAudioSource = row.node;
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: root.reticle_layout ? reticle_body.implicitHeight : main_column.implicitHeight
        focus: true

        Keys.onPressed: event => {
            const before = root.cursor_key();
            const row = root.rows[root.selected];
            if (event.key === Qt.Key_J) {
                root.select_row(root.wrap_index(root.selected, 1, 0, root.rows.length));
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_K) {
                root.select_row(root.wrap_index(root.selected, -1, 0, root.rows.length));
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_L && row && root.is_slider_row(row.type)) {
                if (root.adjust_snap(row.node, 1)) ThemeAudio.play("cursor");
                event.accepted = true;
            } else if (event.key === Qt.Key_H && row && root.is_slider_row(row.type)) {
                if (root.adjust_snap(row.node, -1)) ThemeAudio.play("cursor");
                event.accepted = true;
            } else if (event.key === Qt.Key_M && (event.modifiers & Qt.ShiftModifier)) {
                root.toggle_mute(Pipewire.defaultAudioSource);
                event.accepted = true;
            } else if (event.key === Qt.Key_M && row) {
                root.toggle_mute(row.node);
                event.accepted = true;
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && event.key - Qt.Key_1 < root.device_indices.length) {
                root.select_row(root.device_indices[event.key - Qt.Key_1]);
                root.play_if_moved(before);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && row && !root.is_slider_row(row.type)) {
                root.set_default(row);
                event.accepted = true;
            }
        }

        Loader {
            id: reticle_body
            active: root.reticle_layout
            visible: active
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            sourceComponent: ReticleVolume {
                rows: root.rows
                selected: root.selected
                max_height: root.max_list_height
                row_label: row => root.row_label(row)
                row_key: index => root.row_key(index)
                onPicked: index => root.selected = index
                onDefault_picked: index => root.set_default(root.rows[index])
                onMoved: (index, pct) => {
                    const a = root.rows[index]?.node?.audio;
                    if (a) a.volume = pct / 100;
                }
                onWheeled: (index, event) => root.wheel_adjust(root.rows[index]?.node, event)
                onMute_clicked: index => root.toggle_mute(root.rows[index]?.node)
            }
        }

        ColumnLayout {
            id: main_column
            visible: !root.reticle_layout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 2

            Loader {
                id: sink_ring
                readonly property var sink_audio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
                active: root.st.console_views === "ps2" && !!sink_audio
                visible: active
                Layout.fillWidth: true
                Layout.preferredHeight: active ? Style.px(112) : 0
                Layout.bottomMargin: 6
                sourceComponent: Item {
                    Ps2.SphereRing {
                        readonly property var audio: sink_ring.sink_audio
                        anchors.centerIn: parent
                        width: parent.height
                        value: audio ? audio.volume : 0
                        dimmed: !!audio && audio.muted
                        label: audio ? String(Math.round(audio.volume * 100)) : ""
                        caption: audio && audio.muted ? "Muted" : "Volume"
                    }
                }
            }

            Loader {
                id: watch_gauge
                readonly property var out_audio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
                readonly property var in_audio: Pipewire.defaultAudioSource ? Pipewire.defaultAudioSource.audio : null
                active: root.st.osd_layout === "watch"
                visible: active
                Layout.fillWidth: true
                Layout.preferredHeight: active ? Style.px(100) : 0
                Layout.bottomMargin: 6
                sourceComponent: Goldeneye.GaugeHeader {
                    readonly property var out_node: Pipewire.defaultAudioSink
                    readonly property var in_node: Pipewire.defaultAudioSource
                    readonly property bool out_muted: !!watch_gauge.out_audio && watch_gauge.out_audio.muted
                    readonly property bool out_boost: !!watch_gauge.out_audio && watch_gauge.out_audio.volume > 1.0001
                    readonly property bool in_muted: !!watch_gauge.in_audio && watch_gauge.in_audio.muted
                    size: Style.px(100)
                    value: watch_gauge.out_audio ? watch_gauge.out_audio.volume : 0
                    muted: out_muted
                    label: "VOLUME"

                    Goldeneye.ReadoutLine {
                        Layout.fillWidth: true
                        label: "OUTPUT" + (out_muted ? " · MUTED" : out_boost ? " · BOOST" : "")
                        alert: out_muted || out_boost
                        text: out_node ? out_node.description || out_node.name : "none"
                    }

                    Goldeneye.ReadoutLine {
                        Layout.fillWidth: true
                        label: "INPUT" + (in_muted ? " · MUTED" : "")
                        alert: in_muted
                        digits: watch_gauge.in_audio ? String(Math.round(watch_gauge.in_audio.volume * 100)) : ""
                        unit: watch_gauge.in_audio ? "%" : ""
                        text: in_node ? in_node.description || in_node.name : "none"
                    }
                }
            }

            ListView {
                id: rows_list
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, root.max_list_height)
                visible: !root.reticle_layout
                clip: true
                spacing: 2
                model: root.reticle_layout ? [] : root.rows
                currentIndex: root.selected

                delegate: Column {
                    id: row_wrap
                    required property var modelData
                    required property int index

                    width: rows_list.width
                    spacing: 2

                    // Accepting the wheel here keeps it from scrolling the list.
                    WheelHandler {
                        enabled: root.is_slider_row(row_wrap.modelData.type)
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            root.wheel_adjust(row_wrap.modelData.node, event);
                            event.accepted = true;
                        }
                    }

                    MenuSection {
                        visible: row_wrap.index === 0 || root.section_of(root.rows[row_wrap.index - 1].type) !== root.section_of(row_wrap.modelData.type)
                        topPadding: row_wrap.index === 0 ? 0 : 6
                        label: root.section_of(row_wrap.modelData.type)
                    }

                    Loader {
                        active: root.st.console_views === "snes"
                        visible: active
                        width: row_wrap.width
                        sourceComponent: Snes.SnesVolumeRow {
                            readonly property var audio: row_wrap.modelData.node?.audio
                            label: root.row_label(row_wrap.modelData)
                            key: root.row_key(row_wrap.index)
                            selected: row_wrap.index === root.selected
                            level_row: root.is_slider_row(row_wrap.modelData.type)
                            is_default: row_wrap.modelData.node === Pipewire.defaultAudioSink || row_wrap.modelData.node === Pipewire.defaultAudioSource
                            searchable: !level_row || row_wrap.modelData.type === "stream"
                            volume: audio ? audio.volume : 0
                            muted: !!audio && audio.muted
                            onClicked: {
                                root.selected = row_wrap.index;
                                if (!level_row) root.set_default(row_wrap.modelData);
                            }
                            onMoved: v => {
                                if (audio) audio.volume = v;
                            }
                            onMute_clicked: root.toggle_mute(row_wrap.modelData.node)
                        }
                    }

                    Loader {
                        active: root.capsules && root.is_slider_row(row_wrap.modelData.type)
                        visible: active
                        width: row_wrap.width
                        sourceComponent: Modern.CapsuleSlider {
                            readonly property bool is_source: row_wrap.modelData.type === "source_slider"
                            value: node.audio ? node.audio.volume : 0
                            muted: !!node.audio && node.audio.muted
                            glyph: is_source ? (muted ? "󰍭" : "󰍬") : muted ? "󰖁" : "󰕾"
                            label: root.row_label(row_wrap.modelData)
                            selected: row_wrap.index === root.selected
                            node: row_wrap.modelData.node
                            peaks_on: root.peaks_on
                            onMoved: v => {
                                if (node.audio) node.audio.volume = v;
                            }
                            onMute_clicked: root.toggle_mute(node)
                        }
                    }

                    MenuRow {
                        id: vol_row
                        visible: root.st.console_views !== "snes" && !(root.capsules && root.is_slider_row(row_wrap.modelData.type))
                        width: row_wrap.width
                        height: Style.px(22)
                        selected: row_wrap.index === root.selected
                        key: root.row_key(row_wrap.index)

                        RowLayout {
                            visible: !root.is_slider_row(row_wrap.modelData.type)
                            anchors.fill: parent
                            anchors.leftMargin: 6 + vol_row.inset
                            anchors.rightMargin: 6 + vol_row.key_space
                            spacing: 6

                            Loader {
                                active: root.cd
                                visible: root.cd
                                sourceComponent: Ps1.TrackBox {
                                    size: vol_row.height - 4
                                    number: root.track_number(row_wrap.index)
                                    lit: row_wrap.modelData.node === Pipewire.defaultAudioSink || row_wrap.modelData.node === Pipewire.defaultAudioSource
                                }
                            }

                            RowLabel {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                label: root.row_label(row_wrap.modelData)
                                color: vol_row.fg((row_wrap.modelData.node === Pipewire.defaultAudioSink || row_wrap.modelData.node === Pipewire.defaultAudioSource) ? root.st.text_accent : root.st.text_fg)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-1)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !root.is_slider_row(row_wrap.modelData.type)
                            onClicked: {
                                root.selected = row_wrap.index;
                                root.set_default(row_wrap.modelData);
                            }
                        }

                        RowLayout {
                            visible: root.is_slider_row(row_wrap.modelData.type)
                            anchors.fill: parent
                            anchors.leftMargin: 6 + vol_row.inset
                            anchors.rightMargin: 6 + vol_row.key_space
                            spacing: 6

                            Loader {
                                active: root.cd && row_wrap.modelData.type === "stream"
                                visible: active
                                sourceComponent: Ps1.TrackBox {
                                    size: vol_row.height - 4
                                    number: root.track_number(row_wrap.index)
                                    lit: vol_row.selected
                                }
                            }

                            RowLabel {
                                Layout.preferredWidth: Style.px(90)
                                elide: Text.ElideRight
                                label: root.row_label(row_wrap.modelData)
                                searchable: row_wrap.modelData.type === "stream"
                                color: vol_row.fg(root.st.text_fg)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-1)
                            }

                            Loader {
                                active: root.cd
                                visible: root.cd
                                Layout.fillWidth: true
                                Layout.preferredHeight: Style.px(12)
                                sourceComponent: Ps1.VuMeter {
                                    levels: root.channel_levels(row_wrap.modelData.node)
                                    muted: !!row_wrap.modelData.node?.audio && row_wrap.modelData.node?.audio.muted
                                    onMoved: v => {
                                        if (row_wrap.modelData.node?.audio) row_wrap.modelData.node.audio.volume = v;
                                    }
                                }
                            }

                            Slider {
                                visible: !root.cd
                                Layout.fillWidth: true
                                on_selection: vol_row.selected
                                value: row_wrap.modelData.node?.audio ? row_wrap.modelData.node?.audio.volume : 0
                                onMoved: v => {
                                    if (row_wrap.modelData.node?.audio) row_wrap.modelData.node.audio.volume = v;
                                }
                            }

                            Text {
                                visible: root.st.console_views === "nes"
                                text: Math.round((row_wrap.modelData.node?.audio ? row_wrap.modelData.node?.audio.volume : 0) * 100) + "%"
                                color: vol_row.fg(root.st.text_fg)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-4)
                            }

                            Text {
                                text: row_wrap.modelData.node?.audio && row_wrap.modelData.node?.audio.muted ? "" : ""
                                color: vol_row.fg(root.st.text_primary)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-1)

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.toggle_mute(row_wrap.modelData.node)
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: !root.reticle_layout && root.streams.length === 0
                Layout.topMargin: 6
                text: "No apps playing"
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }
        }
    }
}
