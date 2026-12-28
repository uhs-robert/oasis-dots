import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.ui.menu
import qs.theme
import qs.styles.modern.widgets as Modern
import qs.ui.gauges
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import qs.core

Popup {
    id: root

    popup_name: "system"
    // Under the dials the card is as wide as the Weather menu's in every position: the same three sizing properties as
    // WeatherPopup.qml (tests/system_dials.js holds them together).
    preferred_width: root.dials ? 440 : root.grid_active ? Style.grid_width("system", 440) : 340
    fit_island: root.dials
    min_width: root.dials ? 360 : 0
    title_value: root.grid_active ? root.title_word : ""
    title_status: root.grid_active || root.st.title_status
    footer_override: root.grid_active ? "Enter or b open btop · q close" : ""
    footer_hint: "b/Enter btop · q close"
    body_height: content.implicitHeight + 24

    // Checked before grid_active: a style can set both, and the dials then replace the tiles.
    readonly property bool dials: Style.system_layout === "dials"
    readonly property bool grid_active: Style.grid
    readonly property bool readouts: Style.reading_art !== ""
    // The title strip has no color input for its value, so the readout style's red word is markup.
    readonly property string title_word: {
        if (!root.readouts) return Style.grid_cased(root.any_hot ? "Hot" : "Nominal");
        return root.any_hot ? "<font color='" + Style.pal.error + "'>" + Style.grid_cased("Critical") + "</font>" : Style.grid_cased("Nominal");
    }
    // One line, for the reading most likely to do harm.
    readonly property string warning: {
        if (!root.readouts) return "";
        if (root.meter_hot("temperature")) return "WARNING: CORE TEMPERATURE CRITICAL";
        if (root.meter_hot("memory")) return "WARNING: MEMORY CRITICAL";
        return root.meter_hot("cpu") ? "WARNING: PROCESSOR LOAD CRITICAL" : "";
    }
    readonly property bool any_hot: root.stat_rows.some(r => r.kind !== "btop" && root.meter_hot(r.kind))
    // The Reticle tiles read the same text and meters as the rows; the number and unit split at the first non-digit.
    readonly property var reticle_stats: root.stat_rows.filter(r => r.kind !== "btop").map(r => {
        const text = root.value_text(r.kind);
        const split = text.match(/^([\d.]+)(.*)$/);
        return {
            kind: r.kind,
            label: r.label,
            value: split ? split[1] : text,
            unit: !split ? "" : root.readouts ? split[2] : split[2].replace("°", ""),
            sub: r.kind === "memory" && SysStats.has_mem_sample ? SysStats.mem_used_gb.toFixed(1) + " / " + SysStats.mem_total_gb.toFixed(1) + " G" : "",
            gauge: root.meter_value(r.kind),
            hot: root.meter_hot(r.kind),
            warn: root.meter_value(r.kind) >= 0.85,
            icon: ({ cpu: "cpu", memory: "mem", temperature: "temp" })[r.kind]
        };
    })

    readonly property real label_width: label_metrics.height > 0 ? Math.max(40, Math.ceil(label_metrics.advanceWidth("Temp"))) : 40

    FontMetrics {
        id: label_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-1)
    }

    readonly property var stat_rows: {
        const list = [
            { kind: "cpu", label: "CPU", glyph: "" },
            { kind: "memory", label: "RAM", glyph: "" }
        ];
        if (SysStats.has_temp) list.push({ kind: "temperature", label: "Temp", glyph: "" });
        list.push({ kind: "btop", label: "Open btop", glyph: "", key: "b" });
        return list;
    }

    function value_text(kind) {
        if (kind === "cpu") return SysStats.cpu_text;
        if (kind === "memory") return SysStats.mem_text;
        if (kind === "temperature") return SysStats.temp_text;
        return "";
    }

    function meter_value(kind) {
        if (kind === "cpu") return SysStats.cpu_live ? SysStats.cpu_percent / 100 : 0;
        if (kind === "memory") return SysStats.mem_percent / 100;
        if (kind === "temperature") return Math.min(1, SysStats.temp_c / 100);
        return 0;
    }

    readonly property int temp_limit: 80

    function meter_hot(kind) {
        if (kind === "cpu" || kind === "memory") return kind === "cpu" ? SysStats.cpu_live && SysStats.cpu_percent >= 90 : SysStats.mem_percent >= 90;
        if (kind === "temperature") return SysStats.temp_c >= root.temp_limit;
        return false;
    }

    // Sparkline samples scaled 0-1; temperatures span 30-100°C.
    function spark_of(kind) {
        if (kind === "cpu") return SysStats.cpu_history.map(v => v / 100);
        if (kind === "memory") return SysStats.mem_history.map(v => v / 100);
        if (kind === "temperature") return SysStats.temp_history.map(v => (v - 30) / 70);
        return [];
    }

    function open_btop() {
        ThemeAudio.play("confirm");
        Popups.after_close(() => Quickshell.execDetached(["sh", "-c", "t=\"$0\"; [ -x \"$t\" ] || t=\"${TERMINAL:-kitty}\"; exec \"$t\" -e btop", Paths.term_script]));
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: dials_view.item ? dials_view.item.implicitHeight : root.grid_active ? reticle_view.implicitHeight : main_column.implicitHeight
        focus: true

        Keys.onPressed: event => {
            const plain = !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier));
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || (plain && event.key === Qt.Key_B)) {
                root.open_btop();
                event.accepted = true;
            }
        }

        Loader {
            id: dials_view
            active: root.dials
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            sourceComponent: SystemDials {
                cpu: SysStats.cpu_live ? SysStats.cpu_percent : null
                ram: SysStats.has_mem_sample ? SysStats.mem_percent : null
                temp: SysStats.has_temp_sample ? SysStats.temp_c : null
                ram_sub: SysStats.has_mem_sample ? SysStats.mem_used_gb.toFixed(1) + "/" + Math.round(SysStats.mem_total_gb) + " G" : ""
                has_temp: SysStats.has_temp
                cpu_hot: root.meter_hot("cpu")
                ram_hot: root.meter_hot("memory")
                temp_hot: root.meter_hot("temperature")
                temp_limit: root.temp_limit
                onBtop_requested: root.open_btop()
            }
        }

        ReticleSystem {
            id: reticle_view
            visible: root.grid_active && !root.dials
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            stats: root.reticle_stats
            warning: root.warning
            onBtop_requested: root.open_btop()
        }

        ColumnLayout {
            id: main_column
            visible: !root.grid_active && !root.dials
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 4

            Repeater {
                model: root.st.level_layout === "capsule" ? root.stat_rows.filter(r => r.kind !== "btop") : []

                Modern.CapsuleSlider {
                    required property var modelData
                    Layout.fillWidth: true
                    interactive: false
                    glyph: modelData.glyph
                    label: modelData.kind === "memory" && SysStats.has_mem_sample ? "RAM  " + SysStats.mem_used_gb.toFixed(1) + " / " + SysStats.mem_total_gb.toFixed(1) + " GB" : modelData.label
                    readout_text: root.value_text(modelData.kind)
                    value: root.meter_value(modelData.kind)
                    spark: {
                        const s = root.spark_of(modelData.kind);
                        return s.length ? s : [root.meter_value(modelData.kind)];
                    }
                }
            }

            Repeater {
                model: root.stat_rows

                MenuRow {
                    id: stat_row
                    required property var modelData
                    required property int index

                    readonly property bool is_btop: modelData.kind === "btop"

                    visible: stat_row.is_btop || root.st.level_layout !== "capsule"
                    Layout.fillWidth: true
                    height: Style.px(26)
                    clip: true
                    // The stats are read-only; btop is the popup's one action.
                    selected: stat_row.is_btop
                    key: stat_row.modelData.key || ""

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6 + stat_row.inset
                        anchors.rightMargin: 6 + stat_row.key_space
                        spacing: 8

                        Text {
                            text: stat_row.modelData.glyph
                            visible: !stat_row.is_btop
                            color: stat_row.fg(root.st.text_primary)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.font_size
                        }

                        Text {
                            Layout.preferredWidth: stat_row.is_btop ? implicitWidth : root.label_width
                            text: stat_row.modelData.label
                            color: stat_row.fg(root.st.text_fg)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }

                        Meter {
                            Layout.fillWidth: true
                            on_selection: stat_row.selected
                            visible: !stat_row.is_btop
                            value: root.meter_value(stat_row.modelData.kind)
                            hot: root.meter_hot(stat_row.modelData.kind)
                        }

                        Text {
                            visible: !stat_row.is_btop
                            text: root.value_text(stat_row.modelData.kind)
                                + (stat_row.modelData.kind === "memory" && SysStats.has_mem_sample ? " (" + SysStats.mem_used_gb.toFixed(1) + "/" + SysStats.mem_total_gb.toFixed(1) + "GB)" : "")
                            color: stat_row.fg(root.st.text_muted)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-2)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: stat_row.is_btop
                        onClicked: root.open_btop()
                    }
                }
            }
        }
    }
}
