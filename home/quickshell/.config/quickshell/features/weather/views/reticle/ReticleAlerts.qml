import QtQuick
import QtQuick.Layouts
import qs.core
import qs.theme
import qs.styles.reticle.widgets
import qs.features.weather
import "ReticleDetail.js" as Detail
import "ReticleStacks.js" as Stacks

// The Alerts tab in Reticle: one card per alert with a severity tag, the event, the urgency word, and a 24-block bar
// from onset to end (lit to the share of the window that has passed, at the location clock). The selected card opens
// to the description, a DO line and the area and sender; the others stay collapsed to the header and the bar.
// h/l select an alert and j/k scroll the open card (the popup calls scroll_detail); with one alert both scroll it.
Item {
    id: root

    property int alert_cursor: 0
    // Called with the clicked alert index; the popup owns alert_cursor, so clicks report up rather than assign it locally.
    property var on_select: function (i) {}
    property real detail_y: 0
    property var on_detail_scroll: function (y) {}

    readonly property var alerts: WeatherState.alerts
    readonly property int selected_index: Math.max(0, Math.min(root.alerts.length - 1, root.alert_cursor))
    // Collapsed cards beyond this window would push the open card off the popup, so the list slides with the cursor.
    readonly property int window_span: 4
    readonly property int first_shown: Stacks.window_start(root.selected_index, root.alerts.length, root.window_span)
    readonly property var shown: root.alerts.slice(root.first_shown, root.first_shown + root.window_span)
    readonly property int bar_blocks: 24

    readonly property var weekday_names: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    // The open card's flickable, set by the card that owns it, so scroll_detail can reach it.
    property var open_flick: null

    // A different card opens at its top.
    onSelected_indexChanged: root.on_detail_scroll(0)

    // Re-read each minute so an open alert's bar keeps filling.
    property real now_ms: Date.now()

    // The clock time at the location, with the weekday when it is not today there.
    function fmt_time(iso) {
        if (!iso) return "—";
        const d = new Date(iso);
        const shifted = new Date(d.getTime() + WeatherState.utc_offset * 1000);
        const day = shifted.toISOString().substr(0, 10) === WeatherState.location_date_str() ? "" : root.weekday_names[shifted.getUTCDay()] + " ";
        return (day + WeatherState.fmt_location_time(d)).toUpperCase();
    }

    // NWS hard-wraps prose near 70 columns; only join a line that continues in lowercase,
    // so tables, lists and headings keep their breaks.
    function unwrap(text) {
        return (text || "").replace(/-\n(?=[a-z])/g, "-").replace(/([^\n])\n(?=[a-z])/g, "$1 ");
    }

    function scroll_detail(dir) {
        const flick = root.open_flick;
        if (!flick) return;
        flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), flick.contentY + dir * 40));
    }

    Timer {
        interval: 60000
        running: PowerSource.on_ac && root.visible && root.alerts.length > 0
        repeat: true
        onTriggered: root.now_ms = Date.now()
    }

    Text {
        visible: root.alerts.length === 0
        text: "NO ACTIVE ALERTS"
        color: Style.text_dim
        font.family: Style.font_family
        font.pixelSize: Style.fs(-3)
        font.letterSpacing: Style.label_spacing
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        Repeater {
            model: root.shown

            Rectangle {
                id: card
                required property var modelData
                required property int index
                readonly property int alert_index: root.first_shown + card.index
                readonly property bool selected: card.alert_index === root.selected_index
                readonly property color tone: WeatherState.alert_color(card.modelData.severity)

                Layout.fillWidth: true
                Layout.fillHeight: card.selected
                Layout.minimumHeight: card.selected ? Math.round(Style.px(120)) : 0
                implicitHeight: card_column.implicitHeight + 16
                color: card.selected ? Style.selection_bg : "transparent"
                border.width: 1
                border.color: card.selected ? Style.selection_border : Style.frame_border_color

                ColumnLayout {
                    id: card_column
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            implicitWidth: tag_text.implicitWidth + 12
                            implicitHeight: tag_text.implicitHeight + 6
                            color: Qt.alpha(card.tone, 0.12)
                            border.width: 1
                            border.color: card.tone

                            Text {
                                id: tag_text
                                anchors.centerIn: parent
                                text: "■ " + (card.modelData.severity || "").toUpperCase()
                                color: card.tone
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-5)
                                font.letterSpacing: Style.label_spacing
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: card.modelData.event
                            color: Style.text_primary
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-2)
                        }

                        Text {
                            text: (card.modelData.urgency || "").toUpperCase()
                            color: Style.text_muted
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-5)
                            font.letterSpacing: Style.label_spacing
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: root.fmt_time(card.modelData.onset)
                            color: Style.text_muted
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-5)
                        }

                        Gauge {
                            Layout.fillWidth: true
                            mode: "blocks"
                            blocks: root.bar_blocks
                            value: Detail.elapsed_share(Date.parse(card.modelData.onset), Date.parse(card.modelData.ends), root.now_ms)
                            accent: card.tone
                            ink: Style.text_fg
                        }

                        Text {
                            text: root.fmt_time(card.modelData.ends)
                            color: Style.text_muted
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-5)
                        }
                    }

                    Loader {
                        id: open_flick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        active: card.selected
                        visible: card.selected
                        sourceComponent: Flickable {
                            id: flick
                            clip: true
                            contentWidth: width
                            contentHeight: detail_col.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds
                            onContentYChanged: root.on_detail_scroll(flick.contentY)
                            Component.onCompleted: {
                                flick.contentY = root.detail_y;
                                root.open_flick = flick;
                            }
                            Component.onDestruction: if (root.open_flick === flick) root.open_flick = null

                            ColumnLayout {
                                id: detail_col
                                width: flick.width
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: root.unwrap(card.modelData.description)
                                    color: Style.text_fg
                                    font.family: Style.font_family
                                    font.pixelSize: Style.fs(-3)
                                }

                                Rectangle {
                                    visible: card.modelData.instruction !== ""
                                    Layout.fillWidth: true
                                    implicitHeight: 1
                                    color: Style.frame_border_color
                                }

                                RowLayout {
                                    visible: card.modelData.instruction !== ""
                                    Layout.fillWidth: true
                                    spacing: 10

                                    Text {
                                        Layout.alignment: Qt.AlignTop
                                        text: "DO"
                                        color: Style.text_muted
                                        font.family: Style.font_family
                                        font.pixelSize: Style.fs(-5)
                                        font.letterSpacing: Style.label_spacing
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: root.unwrap(card.modelData.instruction)
                                        color: Style.text_primary
                                        font.family: Style.font_family
                                        font.pixelSize: Style.fs(-3)
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        visible: card.selected
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: (card.modelData.area || "").toUpperCase()
                            color: Style.text_dim
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-6)
                            font.letterSpacing: Style.label_spacing
                        }

                        Text {
                            elide: Text.ElideRight
                            Layout.maximumWidth: card_column.width / 2
                            text: (card.modelData.sender || "").toUpperCase()
                            color: Style.text_dim
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-6)
                            font.letterSpacing: Style.label_spacing
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: -1
                    onClicked: root.on_select(card.alert_index)
                }
            }
        }
    }
}
