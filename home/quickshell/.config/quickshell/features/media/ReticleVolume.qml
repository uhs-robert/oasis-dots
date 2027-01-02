import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import qs.theme
import qs.ui.menu
import qs.features.bar
import qs.features.popups.frames
import qs.ui.grid
import qs.styles.reticle.widgets as Reticle

// Reticle's volume sheet: the default output and input as reading tiles, the devices as numbered memory-card slots, then
// one gauge row per app. A view over VolumePopup's rows: the popup keeps the keys and the cursor, `selected` is the row
// index under it, and a click, drag or wheel is reported back as a signal.
ReticleSystemBody {
    id: root

    // The popup's rows, each { type, node }, and the row index under the cursor.
    property var rows: []
    property int selected: -1
    property real max_height: 600
    property var row_label: row => ""
    property var row_key: index => ""

    signal picked(int index)
    signal default_picked(int index)
    signal moved(int index, int pct)
    signal wheeled(int index, var event)
    signal mute_clicked(int index)

    readonly property int cell_gap: Math.round(Style.px(8))
    readonly property int app_row_height: Math.round(Style.px(30))
    readonly property var tile_indices: [root.index_of("sink_slider"), root.index_of("source_slider")]
    readonly property var device_indices: root.rows.map((r, i) => r.type === "sink_device" || r.type === "source_device" ? i : -1).filter(i => i >= 0)
    readonly property var app_indices: root.rows.map((r, i) => r.type === "stream" ? i : -1).filter(i => i >= 0)

    function index_of(type) {
        return root.rows.findIndex(r => r.type === type);
    }

    function audio_of(index) {
        const row = root.rows[index];
        return row && row.node ? row.node.audio : null;
    }

    function level_of(index) {
        const a = root.audio_of(index);
        return a ? a.volume : 0;
    }

    function muted_of(index) {
        const a = root.audio_of(index);
        return !!a && a.muted;
    }

    function is_default(row) {
        return row.node === Pipewire.defaultAudioSink || row.node === Pipewire.defaultAudioSource;
    }

    // Scrolls a device card or app row into view; the tiles above the viewport are always in view.
    function reveal(index) {
        const n = root.app_indices.indexOf(index);
        const item = n >= 0 ? app_repeater.itemAt(n) : cards_repeater.itemAt(root.device_indices.indexOf(index));
        if (!item) return;
        const top = item.mapToItem(body, 0, 0).y;
        if (top < scroller.contentY) scroller.contentY = top;
        else if (top + item.height > scroller.contentY + scroller.height) scroller.contentY = Math.min(scroller.contentHeight, top + item.height) - scroller.height;
    }

    RowLayout {
        id: tiles
        Layout.fillWidth: true
        spacing: root.cell_gap

        Repeater {
            model: root.tile_indices

            Item {
                id: tile_cell
                required property int modelData
                required property int index
                readonly property bool is_out: index === 0
                readonly property bool present: modelData >= 0
                readonly property bool muted: root.muted_of(modelData)
                // A readout draws its own MUTED tag and keeps the level's number.
                readonly property bool readout: Style.reading_art !== ""
                readonly property bool mute_marks: muted && !readout

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                implicitHeight: tile.implicitHeight

                Reticle.ReadingTile {
                    id: tile
                    in_grid: true
                    anchors.fill: parent
                    // A muted tile dims as a whole; the red edge and chip below stay at full strength.
                    opacity: tile_cell.mute_marks ? 0.65 : 1
                    clickable: tile_cell.present
                    adjustable: tile_cell.present
                    kind: tile_cell.is_out ? "output" : "input"
                    label: tile_cell.is_out ? "Output" : "Input"
                    value: !tile_cell.present ? "--" : tile_cell.mute_marks ? Style.grid_cased("Mute") : String(Math.round(root.level_of(tile_cell.modelData) * 100))
                    unit: tile_cell.present && !tile_cell.mute_marks ? "%" : ""
                    sub: !tile_cell.present ? "None" : root.row_label(root.rows[tile_cell.modelData])
                    detail: sub
                    selectable: true
                    silenced: tile_cell.muted
                    icon_art: Component {
                        BarIcon {
                            name: tile_cell.is_out ? "volume" : "voxtype"
                            variant: !tile_cell.is_out ? "idle" : tile_cell.muted ? "muted" : root.level_of(tile_cell.modelData) <= 0.33 ? "low" : root.level_of(tile_cell.modelData) <= 0.66 ? "mid" : "high"
                            glyph_size: Math.round(Style.px(27))
                        }
                    }
                    gauge: tile_cell.present ? root.level_of(tile_cell.modelData) : -1
                    selected: root.selected === tile_cell.modelData
                    onClicked: root.picked(tile_cell.modelData)
                    onMoved: pct => root.moved(tile_cell.modelData, pct)
                    onWheeled: event => root.wheeled(tile_cell.modelData, event)
                }

                GridTile {
                    anchors.fill: parent
                    visible: tile_cell.mute_marks
                    plain: true
                    line_color: Style.pal.error
                }

                GridTile {
                    visible: tile_cell.mute_marks
                    small: true
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: Math.round(Style.px(8))
                    anchors.rightMargin: Math.round(Style.px(10))
                    width: chip_text.implicitWidth + Math.round(Style.px(8))
                    height: chip_text.implicitHeight + Math.round(Style.px(2))
                    line_color: Style.pal.error

                    Text {
                        id: chip_text
                        anchors.centerIn: parent
                        text: Style.grid_cased("Muted")
                        color: Style.pal.error
                        font.family: Style.grid_label_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: Style.grid_tracking / 2
                    }
                }
            }
        }
    }

    // Cards and apps share one viewport, so a long device or app list scrolls under the cap and the footer stays on screen.
    Flickable {
        id: scroller
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(body.implicitHeight, Math.max(3 * root.app_row_height, root.max_height - tiles.implicitHeight - root.cell_gap))
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: body
            width: scroller.width
            spacing: root.cell_gap

            ReticleSectionLabel {
                id: devices_label
                in_grid: true
                visible: root.device_indices.length > 0
                label: "Devices"
            }

            GridLayout {
                id: cards
                Layout.fillWidth: true
                visible: root.device_indices.length > 0
                columns: 2
                columnSpacing: root.cell_gap
                rowSpacing: root.cell_gap
                uniformCellWidths: true

                Repeater {
                    id: cards_repeater
                    model: root.device_indices

                    Reticle.CardSlot {
                        id: card
                        in_grid: true
                        required property int modelData
                        readonly property var row: root.rows[modelData]
                        readonly property bool is_out: row.type === "sink_device"
                        readonly property bool is_default: root.is_default(row)

                        Layout.fillWidth: true
                        label: Style.grid_cased((is_out ? "Out" : "In") + (is_default ? " / default" : ""))
                        name: root.row_label(row)
                        key: root.row_key(modelData)
                        kind: "device"
                        index: root.device_indices.indexOf(card.modelData)
                        selected: root.selected === modelData
                        onClicked: {
                            root.picked(modelData);
                            root.default_picked(modelData);
                        }

                        Rectangle {
                            parent: card
                            visible: card.is_default
                            x: 0
                            y: 0
                            width: Math.round(Style.px(3))
                            height: card.height
                            color: Style.text_accent
                        }
                    }
                }

                // An odd count leaves the last cell as the empty slot.
                Reticle.CardSlot {
                    in_grid: true
                    kind: "device"
                    visible: root.device_indices.length % 2 === 1
                    Layout.fillWidth: true
                    dashed: true
                }
            }

            ReticleSectionLabel {
                id: apps_label
                in_grid: true
                label: "Apps"
            }

        Column {
            id: apps
            Layout.fillWidth: true
            visible: root.app_indices.length > 0

            // One width for every row, so the gauges stay aligned.
            readonly property real name_width: Array.from(apps.children).reduce((w, row) => Math.min(Math.round(Style.px(220)), Math.max(w, row.name_width || 0)), Math.round(Style.px(140)))

            Repeater {
                id: app_repeater
                model: root.app_indices

                delegate: Item {
                    id: app
                    required property int modelData
                    readonly property bool is_selected: root.selected === modelData
                    readonly property bool muted: root.muted_of(modelData)
                    readonly property real name_width: Math.ceil(name_label.implicitWidth)

                    width: apps.width
                    height: root.app_row_height

                    GridTile {
                        id: app_tile
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        visible: app.is_selected
                        picked: true
                        kind: "app"
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Math.round(Style.px(8)) + (app.is_selected ? app_tile.cursor_room : 0)
                        anchors.rightMargin: Math.round(Style.px(8))
                        spacing: Math.round(Style.px(12))

                        // RowLabel underlines the `/` query; the caps are a font setting so the match runs on the real name.
                        RowLabel {
                            id: name_label
                            Layout.preferredWidth: apps.name_width
                            elide: Text.ElideRight
                            label: root.row_label(root.rows[app.modelData])
                            font.capitalization: Style.grid_sub_upper ? Font.AllUppercase : Font.MixedCase
                            color: app.is_selected && Style.selection_inverse ? Style.selection_fg : app.muted ? app_tile.muted_ink : Style.text_fg
                            font.family: Style.grid_label_font
                            font.pixelSize: Style.fs(-3)
                            font.letterSpacing: Style.grid_sub_tracking / 2
                        }

                        GridGauge {
                            id: app_gauge
                            kind: "app"
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(Style.px(8))
                            mode: "blocks"
                            blocks: 10
                            value: root.level_of(app.modelData)
                            // Muted dims the gauge to 35 percent, as SheetOsd does.
                            opacity: app.muted ? 0.35 : 1

                            MouseArea {
                                anchors.fill: parent
                                anchors.topMargin: -Math.round(Style.px(8))
                                anchors.bottomMargin: -Math.round(Style.px(8))
                                onPressed: mouse => report(mouse.x)
                                onPositionChanged: mouse => {
                                    if (pressed) report(mouse.x);
                                }

                                function report(x) {
                                    root.moved(app.modelData, Math.round(Math.max(0, Math.min(1, x / width)) * 100));
                                }
                            }
                        }

                        Text {
                            Layout.preferredWidth: Math.round(Style.px(44))
                            horizontalAlignment: Text.AlignRight
                            text: app.muted ? Style.grid_cased("Mute") : Math.round(root.level_of(app.modelData) * 100) + "%"
                            color: app.is_selected && Style.selection_inverse ? Style.selection_fg : app.muted ? Style.pal.error : app_tile.muted_ink
                            font.family: Style.grid_label_font
                            font.pixelSize: Style.fs(-4)
                        }

                        GridTile {
                            Layout.preferredWidth: Math.round(Style.px(18))
                            Layout.preferredHeight: Math.round(Style.px(18))
                            small: true
                            line_color: app.muted ? Style.pal.error : app.is_selected && Style.selection_inverse ? Style.selection_fg : Qt.alpha(Style.text_fg, 0.4)

                            Text {
                                anchors.centerIn: parent
                                text: "M"
                                color: app.is_selected && Style.selection_inverse ? Style.selection_fg : app.muted ? Style.pal.error : app_tile.muted_ink
                                font.family: Style.number_segmented ? Style.grid_label_font : Style.number_font
                                font.pixelSize: Style.fs(-5)
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.mute_clicked(app.modelData)
                            }
                        }
                    }

                    // Accepting the wheel here keeps it from scrolling the viewport.
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            root.wheeled(app.modelData, event);
                            event.accepted = true;
                        }
                    }
                }
            }
        }

            Text {
                visible: root.app_indices.length === 0
                text: Style.grid_all_cased("No apps playing")
                color: Style.text_dim
                font.family: Style.font_family
                font.pixelSize: Style.fs(-2)
            }
        }
    }
}
