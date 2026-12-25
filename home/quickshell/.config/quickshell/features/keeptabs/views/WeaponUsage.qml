pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.theme
import qs.features.keeptabs
import qs.features.popups.frames
import qs.styles.halflife.widgets
import qs.features.clock
import "KeeptabsFormat.js" as Fmt
import "WeaponFormat.js" as Hev
import "../UsageProjection.js" as Proj

// The Usage tab as HEV HUD readouts side by side, each showing what is left of a limit: the session as health, the
// week as the suit, a third limit as ammunition, any further ones as reserve bars. Contract as in UsageView.
Item {
    id: root

    property var st: Style
    property bool draws_footer: true
    readonly property real wanted_height: main_column.implicitHeight

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property color hl: Style.text_primary
    readonly property color hl_t: Style.text_muted
    // Other styles leave these tokens transparent, so a borrowed layout falls back to the palette.
    readonly property color hairline: Style.hairline.a > 0 ? Style.hairline : Qt.alpha(Style.pal.fg_strong, 0.55)
    readonly property color hairline_dim: Style.hairline_dim.a > 0 ? Style.hairline_dim : Qt.alpha(Style.pal.fg_strong, 0.24)

    readonly property var rows: ClaudeUsageState.rows
    readonly property var session_row: root.rows.find(r => /session/i.test(r.label)) || null
    readonly property var weekly_row: root.rows.find(r => /week/i.test(r.label) && r !== root.session_row) || null
    readonly property var other_rows: root.rows.filter(r => r !== root.session_row && r !== root.weekly_row)
    readonly property var third_row: root.other_rows.length > 0 ? root.other_rows[0] : null
    readonly property var reserve_rows: root.other_rows.slice(1)
    readonly property string zone: Hev.common_zone(root.rows)

    readonly property bool alarm: ClaudeUsageState.warning
    readonly property string voice_text: {
        if (!root.alarm) return "";
        const label = ClaudeUsageState.warnings[0].label;
        if (/session/i.test(label)) return "WARNING: SESSION RESERVES CRITICAL";
        if (/week/i.test(label)) return "WARNING: WEEKLY RESERVES CRITICAL";
        return "WARNING: " + label.toUpperCase() + " RESERVES LOW";
    }

    function remaining(row) {
        return row ? Math.max(0, Math.min(100, 100 - row.percent)) : 0;
    }

    function tone_of(row) {
        return row ? Fmt.context_bar_color(row.percent, root.colors) : root.hl;
    }

    // Weekly limits only: the bar projects nothing for the session.
    function note_of(row) {
        if (!row) return "";
        const projection = ClaudeUsageState.projection_of(row);
        let today = false;
        if (projection.over) {
            const hit = Proj.project(row.percent, ClaudeUsageState.reset_ms[row.resets], ClaudeUsageState.now_ms);
            // The same half hour Proj.when_label rounds by.
            today = new Date(hit.full_ms + 30 * 60000).toDateString() === new Date(ClaudeUsageState.now_ms).toDateString();
        }
        return Hev.recharge_note(row.percent, projection, today);
    }

    function note_color(row) {
        if (!row) return root.st.text_dim;
        if (row.percent >= 85) return Style.pal.error;
        return ClaudeUsageState.projection_of(row).over ? Style.pal.warning : root.st.text_dim;
    }

    function charger_text(row) {
        return row && row.resets !== "" ? "HEV CHARGER ONLINE" : "HEV CHARGER OFFLINE";
    }

    component Caps: Text {
        color: root.hl_t
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-6)
        font.bold: true
        font.letterSpacing: 1
    }

    // A readout line; it shrinks rather than cuts when the panel is narrow.
    component Line: Text {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 7
        elide: Text.ElideRight
        color: root.st.text_dim
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-5)
        font.letterSpacing: 1
    }

    ColumnLayout {
        id: main_column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 6

        Line {
            text: ClaudeUsageState.loading ? "Loading…" : ClaudeUsageState.error ? ClaudeUsageState.error
                : ["Claude usage", ClaudeUsageState.updated > 0 ? "updated " + TimeFormat.format(new Date(ClaudeUsageState.updated)) : "", root.zone ? "resets " + root.zone : ""].filter(part => part).join(" · ")
            color: ClaudeUsageState.error && !ClaudeUsageState.loading ? Style.pal.warning : root.st.text_muted
            font.pixelSize: root.st.fs(-2)
            font.bold: true
            font.letterSpacing: 0
        }

        WeaponWarning {
            Layout.fillWidth: true
            visible: root.alarm
            st: root.st
            tone: Theme.theme_label
            text: root.voice_text
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 24
            Layout.bottomMargin: 24
            visible: root.rows.length === 0 && !ClaudeUsageState.loading
            text: ClaudeUsageState.error ? "" : "No usage data yet"
            color: root.st.text_dim
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-1)
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 2
            visible: root.rows.length > 0
            color: root.hairline
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: root.rows.length > 0
            spacing: 12

            Gauge {
                row: root.session_row
                fallback_name: "SESSION"
                icon: "cross"
            }

            Divider {}

            Gauge {
                row: root.weekly_row
                fallback_name: "WEEK"
                icon: "shield"
            }

            Divider {
                visible: root.third_row !== null
            }

            Gauge {
                visible: root.third_row !== null
                row: root.third_row
                icon: "round"
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 4
            visible: root.reserve_rows.length > 0
            color: root.hairline_dim
        }

        Repeater {
            model: root.reserve_rows

            ColumnLayout {
                id: reserve
                required property var modelData
                readonly property color tone: root.tone_of(reserve.modelData)
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Caps {
                        Layout.preferredWidth: Math.round(main_column.width * 0.28)
                        elide: Text.ElideRight
                        text: Hev.limit_name(reserve.modelData.label)
                        color: root.hl
                    }

                    SkewBar {
                        Layout.fillWidth: true
                        Layout.rightMargin: 4
                        cells: 24
                        implicitHeight: 8
                        value: root.remaining(reserve.modelData) / 100
                        on_color: reserve.tone
                    }

                    Text {
                        text: root.remaining(reserve.modelData) + "%"
                        color: reserve.tone
                        font.family: Style.number_font
                        font.pixelSize: root.st.fs(-2)
                        font.bold: true
                    }

                    Caps {
                        text: "LEFT"
                    }
                }

                Line {
                    text: [root.charger_text(reserve.modelData) + (reserve.modelData.resets ? " " + Hev.reset_text(reserve.modelData.resets, root.zone) : ""), root.note_of(reserve.modelData)].filter(part => part).join(" · ")
                }
            }
        }

        MenuFooter {
            Layout.fillWidth: true
            Layout.topMargin: 2
            text: "r refresh · Tab agents · ? help · q close"
        }
    }

    component Divider: Rectangle {
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        color: root.hairline_dim
    }

    // One readout: icon and remaining percent, a skewed bar, the limit and how much is used, then the charger lines.
    component Gauge: ColumnLayout {
        id: gauge
        property var row: null
        property string fallback_name: ""
        property string icon: "cross"
        readonly property real left_pct: root.remaining(gauge.row)
        readonly property color tone: root.tone_of(gauge.row)

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignTop
        spacing: 4

        RowLayout {
            spacing: 8

            GaugeIcon {
                kind: gauge.icon
                level: gauge.left_pct / 100
                tone: gauge.tone
            }

            Row {
                spacing: 2

                Text {
                    text: gauge.row ? String(Math.round(gauge.left_pct)) : "--"
                    color: gauge.tone
                    font.family: Style.number_font
                    font.pixelSize: 34
                    font.bold: true
                    lineHeight: 0.9
                }

                Text {
                    text: "%"
                    color: root.hl_t
                    font.family: Style.number_font
                    font.pixelSize: 12
                    font.bold: true
                }
            }
        }

        SkewBar {
            Layout.fillWidth: true
            Layout.rightMargin: 5
            value: gauge.left_pct / 100
            on_color: gauge.tone
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: 5
            spacing: 4

            Caps {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 7
                elide: Text.ElideRight
                text: gauge.row ? Hev.limit_name(gauge.row.label) : gauge.fallback_name
                color: root.hl
            }

            Caps {
                visible: gauge.row !== null
                text: gauge.row ? gauge.row.percent + "% USED" : ""
            }
        }

        Line {
            text: root.charger_text(gauge.row)
        }

        Line {
            text: gauge.row && gauge.row.resets !== "" ? Hev.reset_text(gauge.row.resets, root.zone) : " "
        }

        Line {
            text: root.note_of(gauge.row) || " "
            color: root.note_color(gauge.row)
        }
    }

    // The health cross, or an outline (suit shield, ammunition round) that fills from the bottom with what is left.
    component GaugeIcon: Item {
        id: icon
        property string kind: "cross"
        property real level: 0
        property color tone: root.hl
        readonly property string outline: icon.kind === "shield" ? "M13 1.5 23 5.5v8.5c0 6-4.4 10.4-10 12.5C7.4 24.4 3 20 3 14V5.5z"
            : "M8.5 26.5V11.5C8.5 6.5 10.6 3.2 13 1.5c2.4 1.7 4.5 5 4.5 10v15z"
        readonly property real fill_top: height * (1 - icon.level)

        Layout.preferredWidth: 26
        Layout.preferredHeight: 28

        Shape {
            visible: icon.kind === "cross"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillColor: icon.tone
                PathSvg { path: "M9.5 3h7v7.5H24v7h-7.5V25h-7v-7.5H2v-7h7.5z" }
            }
        }

        Shape {
            visible: icon.kind !== "cross"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 1.5
                strokeColor: root.hairline
                fillColor: "transparent"
                PathSvg { path: icon.outline }
            }
        }

        Item {
            y: icon.fill_top
            width: parent.width
            height: parent.height - icon.fill_top
            // A zero-height clip does not clip at all, so an empty outline would draw full.
            visible: icon.kind !== "cross" && height > 0
            clip: true

            Shape {
                y: -icon.fill_top
                width: icon.width
                height: icon.height
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillColor: icon.tone
                    PathSvg { path: icon.outline }
                }
            }
        }
    }
}
