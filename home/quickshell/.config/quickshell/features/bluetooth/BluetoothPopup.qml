pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth as QsBt
import qs.ui.menu
import qs.theme
import qs.styles.nes.widgets as Nes
import qs.styles.ps1.widgets as Ps1
import qs.styles.goldeneye.widgets as Goldeneye
import qs.styles.snes.popups as Snes
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import qs.ui.grid

Popup {
    id: root

    popup_name: "bluetooth"
    preferred_width: root.grid_active ? Style.grid_width("bluetooth", 520) : 260
    title_value: root.grid_active ? Style.grid_cased(root.status_text) : ""
    title_status: root.grid_active || root.st.title_status
    footer_override: root.grid_active ? (root.forget_confirm ? "y forget · n keep" : "h/j/k/l move · Enter connect · t power · Shift+t trust · s scan · x forget · q close") : ""
    footer_hint: root.forget_confirm ? "y forget · n keep" : "j/k move · gg/G first/last · Enter connect · s scan · T trust · x forget · t toggle · q close"
    body_height: Math.max(340, content.implicitHeight + 24)
    jumps_enabled: !root.forget_confirm
    cursor_state: root.selected
    wheel_steps: !root.forget_confirm
    // Row -1 is the adapter's power switch, above the devices.
    onWheel_stepped: (dir, horizontal) => {
        const min = root.has_adapter ? -1 : 0;
        if (!horizontal && !root.slots_hidden) root.selected = root.clamp_index(root.selected, dir, min, root.rows.length - min);
    }

    readonly property bool grid_active: Style.grid
    // Reticle hides the device slots while the adapter is off or missing, so no key may act on a device then.
    readonly property bool slots_hidden: root.grid_active && (!root.has_adapter || !root.adapter.enabled)
    onSlots_hiddenChanged: if (root.slots_hidden) root.selected = root.has_adapter ? -1 : 0
    readonly property var adapter: QsBt.Bluetooth.defaultAdapter
    readonly property bool has_adapter: !!adapter
    readonly property bool scanning: has_adapter && adapter.discovering
    // The grid title status: the scan while it runs, else how many paired devices are linked, "Off" without a powered adapter.
    readonly property string status_text: !root.has_adapter || !root.adapter.enabled ? "Off" : root.scanning ? "Scanning" : root.connected_devices.length + " linked"
    readonly property var devices: has_adapter ? adapter.devices.values.filter(d => d.paired) : []
    // Named unpaired devices while scanning, capped so a busy area cannot outgrow the popup.
    readonly property var nearby: has_adapter ? adapter.devices.values.filter(d => !d.paired && (d === root.pair_target || root.scanning && d.deviceName !== "")).sort((a, b) => a.name.localeCompare(b.name)).slice(0, 8) : []
    readonly property var rows: root.devices.concat(root.nearby)

    // goldeneye: devices as gadgets in the watch's mission wording, with a dial header and segment battery bars.
    readonly property bool link_watch: root.st.link_style === "watch"
    readonly property var connected_devices: root.devices.filter(d => d.connected)
    readonly property var main_device: root.connected_devices.find(d => d.batteryAvailable) || null

    // The device being paired from the nearby list, and how far it got: "pairing", "connecting" or "failed".
    property var pair_target: null
    property string pair_phase: ""

    property bool scan_started_here: false
    property bool forget_confirm: false
    property var forget_target: null

    // The memory card slot screen: each device a block, lit while connected.
    readonly property bool slots: root.st.console_views === "ps1"
    // SNES: devices as party members, each in its own window.
    readonly property bool party: root.st.console_views === "snes"

    // -1 is the power switch above the list.
    property int selected: 0
    onRowsChanged: {
        if (selected >= rows.length) selected = Math.max(0, rows.length - 1);
        Qt.callLater(root.reveal_selected);
    }

    readonly property bool is_open: Popups.open_name === "bluetooth"
    onIs_openChanged: {
        root.forget_confirm = false;
        root.forget_target = null;
        if (is_open) {
            root.selected = root.slots_hidden && root.has_adapter ? -1 : 0;
            // The reset fires no selectedChanged when the cursor was already there, but the list may sit scrolled away.
            Qt.callLater(root.reveal_selected);
        } else {
            if (root.scan_started_here && root.scanning) root.adapter.discovering = false;
            root.scan_started_here = false;
            if (root.pair_phase === "failed") root.clear_pair();
        }
    }
    onJump_first: root.selected = root.has_adapter ? -1 : 0
    onJump_last: if (!root.slots_hidden) root.selected = Math.max(0, root.rows.length - 1)
    search_enabled: !root.forget_confirm && !root.slots_hidden
    search_rows: root.rows.map(d => d.name)
    search_cursor: root.selected
    onSearch_select: index => root.selected = index

    readonly property bool blocked: has_adapter && adapter.state === QsBt.BluetoothAdapterState.Blocked
    // The adapter waiting to power on once its block clears, so a different default adapter is never powered instead.
    property var unblock_target: null
    onAdapterChanged: root.unblock_target = null

    function toggle_power() {
        ThemeAudio.play("confirm");
        if (!root.has_adapter) return;
        // BlueZ cannot power a radio that rfkill soft-blocks, so lift the block first and power on once it clears.
        if (root.blocked) {
            root.unblock_target = root.adapter;
            unblock_timeout.restart();
            // Unblock only this adapter's rfkill switch. Fall back to every Bluetooth radio when sysfs has no index for it.
            Quickshell.execDetached(["sh", "-c", 'i=$(cat /sys/class/bluetooth/"$1"/rfkill*/index 2>/dev/null | head -n 1); exec rfkill unblock "${i:-bluetooth}"', "sh", root.adapter.adapterId]);
            return;
        }
        root.adapter.enabled = !root.adapter.enabled;
    }

    onBlockedChanged: {
        const target = root.unblock_target;
        if (root.blocked || !target || target !== root.adapter) return;
        root.unblock_target = null;
        unblock_timeout.stop();
        target.enabled = true;
    }

    // A hard block (a hardware switch) never clears, so stop waiting rather than power on much later.
    Timer {
        id: unblock_timeout
        interval: 5000
        onTriggered: root.unblock_target = null
    }

    function toggle_scan() {
        ThemeAudio.play("confirm");
        if (!root.has_adapter || !root.adapter.enabled) return;
        const start = !root.adapter.discovering;
        root.adapter.discovering = start;
        root.scan_started_here = start;
    }

    function activate(device) {
        ThemeAudio.play("confirm");
        root.follow(device);
        if (device === root.pair_target && root.pair_phase !== "failed") return;
        if (device === root.pair_target) root.clear_pair();
        if (!device.paired) root.start_pair(device);
        else if (device.connected) device.disconnect();
        else device.connect();
    }

    function start_pair(device) {
        root.pair_target = device;
        root.pair_phase = "pairing";
        root.arm_pair_timer(60000);
        device.pair();
    }

    function clear_pair() {
        pair_timer.stop();
        root.pair_target = null;
        root.pair_phase = "";
    }

    function arm_pair_timer(ms) {
        pair_timer.interval = ms;
        pair_timer.restart();
    }

    function advance_pair() {
        const d = root.pair_target;
        if (!d || root.pair_phase === "failed") return;
        if (d.paired && d.connected) {
            root.clear_pair();
        } else if (d.paired && root.pair_phase === "pairing") {
            d.trusted = true;
            root.pair_phase = "connecting";
            root.arm_pair_timer(20000);
            d.connect();
            Qt.callLater(root.follow, d);
        }
    }

    readonly property int reticle_columns: 2
    // The device grids scroll past most of the screen height, as the volume list does; the power row stays above them.
    readonly property real max_list_height: (root.screen ? root.screen.height : 1080) * 0.6

    // Keeps the selected card in view for every way the selection moves (keys, clicks, search, follow, wheel).
    onSelectedChanged: root.reveal_selected()
    function reveal_selected() {
        if (root.grid_active && !root.slots_hidden) reticle_slots.reveal(root.selected);
    }

    // Reticle's keys over its two grids: the power row (-1), the paired grid, then the nearby grid, each a separate
    // grid, so the vertical step crosses between them here and grid_index handles the moves inside one.
    function reticle_step(dx, dy) {
        const s = root.selected;
        const paired = root.devices.length;
        const total = root.rows.length;
        const cols = root.reticle_columns;
        if (s < 0) return dy > 0 && total > 0 ? 0 : s;
        if (s < paired) {
            const next = root.grid_index(s, dx, dy, paired, cols, root.has_adapter ? -1 : 0);
            if (next === s && dy > 0 && total > paired) return paired + Math.min(s % cols, total - paired - 1);
            return next;
        }
        const next = paired + root.grid_index(s - paired, dx, dy, total - paired, cols, 0);
        if (next === s && dy < 0 && s - paired < cols) {
            if (paired === 0) return root.has_adapter ? -1 : s;
            const last_row = Math.floor((paired - 1) / cols) * cols;
            return Math.min(last_row + (s - paired) % cols, paired - 1);
        }
        return next;
    }

    // Keeps the cursor on a device as it moves from the nearby list to the paired one.
    function follow(device) {
        const i = root.rows.indexOf(device);
        if (i >= 0) root.selected = i;
    }

    function status_label(device) {
        if (root.link_watch) {
            if (device === root.pair_target) return root.pair_phase === "failed" ? "Failed" : "ARMING...";
            if (device.state === QsBt.BluetoothDeviceState.Connecting) return "LINKING...";
            if (device.state === QsBt.BluetoothDeviceState.Disconnecting) return "Disconnecting";
            return device.connected ? "ACTIVE" : device.paired ? "STANDBY" : "";
        }
        if (device === root.pair_target) return root.pair_phase === "pairing" ? "Pairing" : root.pair_phase === "connecting" ? "Connecting" : "Failed";
        if (device.state === QsBt.BluetoothDeviceState.Connecting) return "Connecting";
        if (device.state === QsBt.BluetoothDeviceState.Disconnecting) return "Disconnecting";
        return "";
    }

    function battery_label(device) {
        return device.batteryAvailable ? Math.round(device.battery * 100) + "%" : "";
    }

    Connections {
        target: root.pair_target
        function onPairedChanged() { root.advance_pair(); }
        function onConnectedChanged() { root.advance_pair(); }
        // Pairing can clear just before Paired is set, so wait briefly before calling it a failure.
        function onPairingChanged() { if (!root.pair_target.pairing && root.pair_phase === "pairing") root.arm_pair_timer(2000); }
        function onStateChanged() { if (root.pair_phase === "connecting" && root.pair_target.state === QsBt.BluetoothDeviceState.Disconnected) root.arm_pair_timer(1500); }
    }

    Timer {
        id: pair_timer
        onTriggered: {
            const phase = root.pair_phase;
            root.advance_pair();
            if (root.pair_target && root.pair_phase === phase) root.pair_phase = "failed";
        }
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: main_column.implicitHeight
        focus: true

        Keys.onPressed: event => {
            const before = root.cursor_key();
            if (root.forget_confirm) {
                if (root.is_help_key(event) || event.key === Qt.Key_Q) return;
                if (event.key === Qt.Key_Y && root.forget_target) root.forget_target.forget();
                if (event.key === Qt.Key_Y || event.key === Qt.Key_N || event.key === Qt.Key_Escape) {
                    ThemeAudio.play(event.key === Qt.Key_Y ? "confirm" : "cancel");
                    root.forget_confirm = false;
                    root.forget_target = null;
                }
                event.accepted = true;
                return;
            }

            const row = root.slots_hidden ? undefined : root.rows[root.selected];
            if (root.slots_hidden && (event.key === Qt.Key_J || event.key === Qt.Key_K || event.key === Qt.Key_H || event.key === Qt.Key_L)) {
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_T && (event.modifiers & Qt.ShiftModifier)) {
                if (row && row.paired) {
                    row.trusted = !row.trusted;
                    ThemeAudio.play("confirm");
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_T) {
                root.toggle_power();
                event.accepted = true;
            } else if (event.key === Qt.Key_S) {
                root.toggle_scan();
                event.accepted = true;
            } else if (event.key === Qt.Key_X) {
                if (row && row.paired) {
                    root.forget_target = row;
                    root.forget_confirm = true;
                    ThemeAudio.play("confirm");
                }
                event.accepted = true;
            } else if (root.grid_active && (event.key === Qt.Key_H || event.key === Qt.Key_J || event.key === Qt.Key_K || event.key === Qt.Key_L)) {
                root.selected = root.reticle_step(event.key === Qt.Key_L ? 1 : event.key === Qt.Key_H ? -1 : 0, event.key === Qt.Key_J ? 1 : event.key === Qt.Key_K ? -1 : 0);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_J) {
                const min = root.has_adapter ? -1 : 0;
                root.selected = root.wrap_index(root.selected, 1, min, root.rows.length - min);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_K) {
                const min = root.has_adapter ? -1 : 0;
                root.selected = root.wrap_index(root.selected, -1, min, root.rows.length - min);
                root.play_if_moved(before);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.selected === -1) {
                root.toggle_power();
                event.accepted = true;
            } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && row) {
                root.activate(row);
                event.accepted = true;
            }
        }

        Goldeneye.ScanStatic {
            anchors.fill: main_column
            z: 10
            scanning: root.link_watch && root.scanning
        }

        ColumnLayout {
            id: main_column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 4

            Loader {
                active: root.link_watch && !root.grid_active
                visible: active
                Layout.fillWidth: true
                Layout.bottomMargin: 4
                sourceComponent: Goldeneye.GaugeHeader {
                    readonly property bool off: !root.has_adapter || !root.adapter.enabled
                    size: Style.px(100)
                    value: off ? 0 : root.main_device ? root.main_device.battery : root.devices.length > 0 ? root.connected_devices.length / root.devices.length : 0
                    readout: off ? "--" : root.main_device ? "" : String(root.connected_devices.length)
                    label: root.main_device ? "BATTERY" : "ACTIVE"

                    Goldeneye.ReadoutLine {
                        Layout.fillWidth: true
                        label: off ? "GADGETS OFFLINE" : root.scanning ? "SCANNING..." : "GADGETS"
                        alert: off
                        text: root.has_adapter ? root.adapter.name : "No adapter"
                    }

                    Goldeneye.ReadoutLine {
                        Layout.fillWidth: true
                        label: "ACTIVE"
                        text: root.connected_devices.length > 0 ? root.connected_devices.map(d => d.name).join(", ") : "none"
                    }
                }
            }

            Item {
                visible: root.grid_active
                Layout.fillWidth: true
                implicitHeight: reticle_power.implicitHeight + Style.px(14)

                GridTile {
                    id: power_tile
                    anchors.fill: parent
                    picked: root.selected === -1
                    line_color: root.selected === -1 ? power_tile.base_line : Style.hairline
                    kind: "adapter"
                    pointer_over: power_hover.hovered
                }

                HoverHandler {
                    id: power_hover
                    enabled: root.has_adapter
                }

                ToggleRow {
                    id: reticle_power
                    toggle_key: ""
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.px(10) - reticle_power.pad
                    anchors.rightMargin: Style.px(10) - reticle_power.pad
                    label: root.has_adapter ? root.adapter.name : "No adapter"
                    checked: root.has_adapter && root.adapter.enabled
                    show_state: root.has_adapter
                    ink_selected: root.selected === -1
                    off_ink: power_tile.ink_lifted ? power_tile.muted_ink : reticle_power.st.toggle_off
                    onToggled: {
                        root.selected = -1;
                        root.toggle_power();
                    }
                }
            }

            ToggleRow {
                visible: !root.grid_active
                label: root.has_adapter ? root.adapter.name : "No adapter"
                checked: root.has_adapter && root.adapter.enabled
                show_state: root.has_adapter
                selected: root.selected === -1
                onToggled: {
                    root.selected = -1;
                    root.toggle_power();
                }
            }

            ReticleBluetoothSlots {
                id: reticle_slots
                visible: root.grid_active && root.has_adapter && root.adapter.enabled
                Layout.fillWidth: true
                rows: root.rows
                paired_count: root.devices.length
                nearby_count: root.nearby.length
                selected: root.selected
                columns: root.reticle_columns
                max_height: root.max_list_height - (reticle_power.implicitHeight + Style.px(14) + main_column.spacing)
                scanning: root.scanning
                pair_target: root.pair_target
                pair_phase: root.pair_phase
                onActivated: device => root.activate(device)
            }

            GridTile {
                visible: root.forget_confirm && root.grid_active
                Layout.fillWidth: true
                Layout.topMargin: 6
                implicitHeight: reticle_forget.implicitHeight + Style.px(16)
                line_color: Style.pal.error

                Text {
                    id: reticle_forget
                    anchors.centerIn: parent
                    text: Style.grid_sub_cased("Forget " + (root.forget_target ? root.forget_target.name : "this device") + "? y/n")
                    color: Style.pal.error
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-2)
                    font.letterSpacing: Style.grid_sub_tracking
                }
            }

            Text {
                visible: root.grid_active && (!root.has_adapter || !root.adapter.enabled)
                Layout.topMargin: 6
                text: root.has_adapter ? "Bluetooth is off" : "No adapter"
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            Text {
                visible: root.forget_confirm && !root.grid_active
                Layout.topMargin: 6
                text: "Forget " + (root.forget_target ? root.forget_target.name : "this device") + "? y/n"
                color: Style.pal.error
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            MenuSection {
                visible: root.link_watch && !root.grid_active
                Layout.fillWidth: true
                Layout.topMargin: 6
                label: root.has_adapter && root.adapter.enabled ? "GADGETS" : "GADGETS OFFLINE"
            }

            Text {
                visible: root.devices.length === 0 && !root.grid_active
                Layout.topMargin: 6
                text: "No paired devices"
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            Repeater {
                model: root.party && !root.grid_active ? root.devices : []
                delegate: party_delegate
            }

            Repeater {
                model: root.party || root.grid_active ? [] : root.devices
                delegate: row_delegate
            }

            MenuSection {
                visible: (root.scanning || root.nearby.length > 0) && !root.grid_active
                Layout.fillWidth: true
                Layout.topMargin: 8
                label: root.link_watch ? (root.scanning ? "NEARBY · SCANNING..." : "NEARBY") : root.scanning ? "Nearby · scanning" : "Nearby"
            }

            Text {
                visible: root.scanning && root.nearby.length === 0 && !root.grid_active
                text: "Looking for devices"
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            Repeater {
                model: root.party && !root.grid_active ? root.nearby : []
                delegate: party_delegate
            }

            Repeater {
                model: root.party || root.grid_active ? [] : root.nearby
                delegate: row_delegate
            }
        }
    }

    Component {
        id: party_delegate

        Snes.SnesDeviceRow {
            required property var modelData
            readonly property int row_index: root.rows.indexOf(modelData)

            Layout.fillWidth: true
            Layout.topMargin: row_index === 0 ? 6 : 0
            device: modelData
            status: root.status_label(modelData)
            selected: row_index === root.selected
            onClicked: root.activate(modelData)
        }
    }

    Component {
        id: row_delegate

        MenuRow {
            id: device_row
            required property var modelData
            readonly property int row_index: root.rows.indexOf(device_row.modelData)
            readonly property string status: root.status_label(device_row.modelData)

            Layout.fillWidth: true
            Layout.topMargin: device_row.row_index === 0 ? 6 : 0
            height: root.slots ? Style.px(30) : Style.px(22)
            selected: device_row.row_index === root.selected

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6 + device_row.inset
                anchors.rightMargin: 6 + device_row.key_space
                spacing: root.slots ? 8 : 6

                Loader {
                    active: root.slots
                    visible: active
                    sourceComponent: Ps1.MemBlock {
                        size: device_row.height - 4
                        glyph: device_row.modelData.connected ? "󰂱" : "󰂯"
                        glyph_color: device_row.modelData.connected ? Style.pal.primary_light : root.st.text_dim
                        lit: device_row.modelData.connected
                    }
                }

                Text {
                    visible: !root.slots
                    text: device_row.modelData.connected ? "󰂱" : "󰂯"
                    color: device_row.fg(device_row.modelData.connected ? root.st.text_primary : root.st.text_dim)
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-1)
                }

                RowLabel {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    label: device_row.modelData.name
                    color: device_row.fg(device_row.modelData.connected ? root.st.text_accent : root.st.text_fg)
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-1)
                }

                Text {
                    visible: device_row.status !== ""
                    text: device_row.status
                    color: device_row.fg(device_row.status === "Failed" ? Style.pal.error : root.st.text_muted)
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-2)
                }

                Loader {
                    active: root.st.console_views === "nes" && device_row.modelData.batteryAvailable
                    visible: active
                    sourceComponent: Nes.CoinMeter {
                        size: 12
                        value: device_row.modelData.battery
                    }
                }

                Goldeneye.SegmentStrip {
                    visible: root.link_watch && device_row.modelData.batteryAvailable
                    value: device_row.modelData.batteryAvailable ? device_row.modelData.battery : 0
                }

                Text {
                    visible: root.battery_label(device_row.modelData) !== "" && !root.link_watch
                    text: root.battery_label(device_row.modelData)
                    color: device_row.fg(root.st.text_muted)
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-2)
                }

                Text {
                    visible: device_row.modelData.paired && device_row.modelData.trusted
                    text: "󰕥"
                    color: device_row.fg(root.st.text_muted)
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-2)
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.activate(device_row.modelData)
            }
        }
    }
}
