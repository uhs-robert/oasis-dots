import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.menu
import qs.ui.scroll
import qs.features.weather

// A row per alert over an outlined bulletin box. h/l pick the alert and j/k scroll its text (scroll_detail, which the
// popup's key handler calls).
Item {
    id: root

    property int alert_cursor: 0
    property var on_select: function (i) {}
    property real detail_y: 0
    property var on_detail_scroll: function (y) {}

    readonly property var alerts: WeatherState.alerts
    // The popup never clamps its cursor, so a shorter list would leave it past the end.
    readonly property int cursor_index: Math.max(0, Math.min(root.alerts.length - 1, root.alert_cursor))
    readonly property var selected: root.alerts[root.cursor_index]
    readonly property int row_h: Style.px(28)

    function fmt_time(iso) {
        if (!iso) return "—";
        const d = new Date(iso);
        const shifted = new Date(d.getTime() + WeatherState.utc_offset * 1000);
        const day = shifted.toISOString().substr(0, 10) === WeatherState.location_date_str() ? "" : Qt.formatDate(new Date(shifted.toISOString().substr(0, 10) + "T00:00:00"), "ddd") + " ";
        return day + WeatherState.fmt_location_time(d);
    }

    // NWS hard-wraps prose near 70 columns; only join a line that continues in lowercase,
    // so tables, lists and headings keep their breaks.
    function unwrap(text) {
        return (text || "").replace(/-\n(?=[a-z])/g, "-").replace(/([^\n])\n(?=[a-z])/g, "$1 ");
    }

    function scroll_detail(dir) {
        detail.contentY = Math.max(0, Math.min(Math.max(0, detail.contentHeight - detail.height), detail.contentY + dir * 40));
    }

    onAlert_cursorChanged: list.positionViewAtIndex(root.alert_cursor, ListView.Contain)
    // The popup zeroes this when another alert comes up.
    onDetail_yChanged: if (root.detail_y === 0) detail.contentY = 0

    component Body: BenchText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        BenchRule {
            label: root.alerts.length + (root.alerts.length === 1 ? " ALERT" : " ALERTS")
        }

        // At most three rows show; the rest scroll so the bulletin keeps most of the height.
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(3, root.alerts.length) * (root.row_h + spacing) - spacing
            visible: root.alerts.length > 0
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: root.alerts
            onCountChanged: Qt.callLater(() => list.positionViewAtIndex(root.alert_cursor, ListView.Contain))

            delegate: MenuRow {
                id: alert_row
                required property var modelData
                required property int index
                readonly property color severity_color: WeatherState.alert_color(alert_row.modelData.severity)

                width: ListView.view.width
                height: root.row_h
                selected: alert_row.index === root.cursor_index

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6 + alert_row.inset
                    anchors.rightMargin: 8
                    spacing: 10

                    BenchText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        size: -2
                        elide: Text.ElideRight
                        text: "! " + alert_row.modelData.event.toUpperCase()
                        color: alert_row.fg(alert_row.severity_color)
                    }

                    BenchText {
                        text: alert_row.modelData.severity.toUpperCase()
                        color: alert_row.fg(alert_row.severity_color)
                    }

                    BenchText {
                        visible: text !== ""
                        text: WeatherState.fmt_until(alert_row.modelData.ends).toUpperCase()
                        color: alert_row.fg(Style.text_dim)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.on_select(alert_row.index)
                }
            }
        }

        BenchRule {
            label: "BULLETIN"
        }

        BenchCell {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
                id: detail
                anchors.fill: parent
                anchors.margins: 9
                clip: true
                contentWidth: width
                contentHeight: detail_col.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                onContentYChanged: root.on_detail_scroll(detail.contentY)
                Component.onCompleted: detail.contentY = root.detail_y

                ColumnLayout {
                    id: detail_col
                    width: detail.width
                    spacing: 8

                    Body {
                        size: 0
                        text: root.selected ? root.selected.headline || root.selected.event : ""
                        color: root.selected ? WeatherState.alert_color(root.selected.severity) : Style.text_fg
                    }

                    Body {
                        text: root.selected ? (root.fmt_time(root.selected.onset) + " – " + root.fmt_time(root.selected.ends) + " · " + root.selected.area).toUpperCase() : ""
                        color: Style.text_dim
                    }

                    Body {
                        text: root.selected ? root.unwrap(root.selected.description) : ""
                    }

                    Body {
                        visible: !!root.selected && root.selected.instruction !== ""
                        text: root.selected ? "What to do: " + root.unwrap(root.selected.instruction) : ""
                    }
                }
            }

            ScrollCue {
                target: detail
            }
        }

        // The line keeps its place when the text fits, so the box does not change size between alerts.
        BenchText {
            Layout.alignment: Qt.AlignRight
            text: "j/k MORE"
            color: Style.section_fg
            opacity: detail.contentHeight > detail.height ? 1 : 0
        }
    }
}
