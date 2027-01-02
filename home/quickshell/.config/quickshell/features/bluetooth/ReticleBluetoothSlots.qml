import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth as QsBt
import qs.theme
import qs.styles.reticle.widgets as Reticle
import qs.ui.grid
import qs.features.bar
import "ReticleBluetooth.js" as Pb

// Reticle's device view: the paired devices as memory-card slots in two columns, then the nearby ones under a rule. A
// slot has a state label, the name, a shield when trusted and a 10-block battery. The popup owns selection and
// pairing; `rows` is its devices-then-nearby list, and a click calls `activated` with the device. The view is a
// Flickable capped at `max_height`, so a long list scrolls and `reveal` brings a row into view.
Flickable {
    id: root

    property var rows: []
    property int paired_count: 0
    property int nearby_count: 0
    property int selected: 0
    property int columns: 2
    property real max_height: 600
    property bool scanning: false
    property var pair_target: null
    property string pair_phase: ""

    readonly property var cells: Pb.slot_cells(root.paired_count, root.nearby_count, root.scanning, root.columns)

    signal activated(var device)

    Layout.preferredHeight: Math.min(body.implicitHeight + body.y, Math.max(Style.px(120), root.max_height))
    contentWidth: width
    contentHeight: body.implicitHeight + body.y
    clip: true
    interactive: contentHeight > height
    boundsBehavior: Flickable.StopAtBounds

    // A list change resizes the content in the layout's deferred polish, after the popup's own deferred reveal may have
    // read stale card positions, so reveal again once the content height has settled.
    onContentHeightChanged: root.reveal(root.selected)

    // Scrolls the card of popup row `index` into view; the power row (-1) sits above the viewport, so it scrolls to the top.
    function reveal(index) {
        if (index < 0) {
            root.contentY = 0;
            return;
        }
        const in_paired = index < root.paired_count;
        const item = in_paired ? paired_grid.repeater.itemAt(index) : nearby_grid.repeater.itemAt(index - root.paired_count);
        if (!item) return;
        const card_top = item.mapToItem(body, 0, 0).y + body.y;
        // A label set into the border stands body.y above the card, so the scroll keeps it in view.
        const top = Math.max(0, card_top - body.y);
        if (top < root.contentY) root.contentY = top;
        else if (card_top + item.height > root.contentY + root.height) root.contentY = Math.min(root.contentHeight, card_top + item.height) - root.height;
    }

    // The pair phase of `device`, or "" when it is not the one being paired.
    function pair_of(device) {
        return device === root.pair_target ? root.pair_phase : "";
    }

    function link_of(device) {
        return device.state === QsBt.BluetoothDeviceState.Connecting ? "connecting" : device.state === QsBt.BluetoothDeviceState.Disconnecting ? "disconnecting" : "";
    }

    function label_color(label, muted) {
        return label === "CONNECTED" ? Style.pal.ok : label === "FAILED" ? Style.pal.error : label === "PAIRING" || label === "CONNECTING" || label === "DISCONNECTING" ? Style.pal.warning : muted;
    }

    component SlotGrid: GridLayout {
        id: grid
        property var cells: []
        property alias repeater: grid_repeater
        Layout.fillWidth: true
        columns: root.columns
        columnSpacing: Style.px(8)
        rowSpacing: Style.px(8)

        Repeater {
            id: grid_repeater
            model: grid.cells

            Reticle.CardSlot {
                id: slot
                in_grid: true
                required property var modelData
                readonly property var device: slot.modelData.kind === "device" ? root.rows[slot.modelData.row] : null
                readonly property string state_text: slot.device ? Pb.slot_label({ paired: slot.device.paired, connected: slot.device.connected, link: root.link_of(slot.device) }, root.pair_of(slot.device)) : "NEARBY"
                readonly property int blocks: slot.device ? Pb.battery_blocks(slot.device.battery, slot.device.batteryAvailable) : 0

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                kind: slot.device ? "bt_device" : "bt_nearby"
                index: slot.device ? slot.modelData.row : -1
                dashed: slot.modelData.kind === "empty"
                // The state words are the keys label_color matches, in caps; a style without label_caps shows them in sentence case.
                label: Style.grid_upper ? slot.state_text : slot.state_text.charAt(0) + slot.state_text.slice(1).toLowerCase()
                label_color: root.label_color(slot.state_text, slot.muted)
                name: slot.device ? slot.device.name : slot.modelData.text
                mark: slot.device && slot.device.paired && slot.device.trusted ? "\u{f0565}" : ""
                // The style's own shield where its icon set draws one (grid_icons); BarIcon falls back to the glyph.
                mark_art: Style.grid_icons && slot.mark !== "" ? trusted_icon : null

                Component {
                    id: trusted_icon

                    BarIcon {
                        name: "bluetooth"
                        variant: "trusted"
                        glyph: slot.mark
                        tint: slot.muted
                        font_family: Style.font_family
                        glyph_size: Style.fs(-2)
                    }
                }
                selected: !!slot.device && slot.modelData.row === root.selected
                onClicked: if (slot.device) root.activated(slot.device)

                RowLayout {
                    visible: !!slot.device && slot.device.paired
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.px(8)

                    GridGauge {
                        kind: "bt_battery"
                        visible: !!slot.device && slot.device.batteryAvailable
                        Layout.fillWidth: true
                        Layout.preferredHeight: Style.px(8)
                        implicitHeight: Style.px(8)
                        mode: "blocks"
                        blocks: 10
                        value: slot.blocks / 10
                        on_selection: slot.selected && Style.selection_inverse
                        accent: Style.pal.ok
                    }

                    Text {
                        text: slot.device && slot.device.batteryAvailable ? Math.round(slot.device.battery * 100) + "%" : Style.grid_sub_cased("No battery")
                        color: slot.muted
                        font.family: Style.grid_label_font
                        font.pixelSize: Style.fs(-4)
                        font.letterSpacing: slot.device && slot.device.batteryAvailable ? 0 : Style.grid_sub_tracking * 0.75
                    }
                }
            }
        }
    }

    ColumnLayout {
        id: body
        // The viewport clips, so a label set into the top border of the first row needs room above it.
        y: Style.grid_label_place === "border" ? Math.ceil(Style.fs(-5) / 2) : 0
        width: root.width
        spacing: Style.px(8)

        SlotGrid {
            id: paired_grid
            cells: root.cells.paired
        }

        RowLayout {
            visible: root.scanning || root.nearby_count > 0
            Layout.fillWidth: true
            spacing: Style.px(8)

            Rectangle { Layout.preferredWidth: Style.px(14); implicitHeight: 1; color: Style.hairline }

            Text {
                text: Style.grid_cased(root.scanning ? "Nearby / scanning" : "Nearby")
                color: Style.text_muted
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(-5)
                font.letterSpacing: Style.grid_tracking
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Style.hairline }
        }

        SlotGrid {
            id: nearby_grid
            visible: root.nearby_count > 0
            cells: root.cells.nearby
        }
    }
}
