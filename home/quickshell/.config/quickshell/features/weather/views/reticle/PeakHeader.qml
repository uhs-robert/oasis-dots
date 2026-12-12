import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.reticle.widgets
import qs.features.weather
import qs.features.weather.views.shared

// Reticle's weather header, above every tab: a tinted location strip (with an "N ALERTS" tag when alerts are active),
// the boxed condition glyph beside the big temperature, a WIND / UV / AQI readout row and three rows of 15 blocks.
// TEMP runs today's low to high with the current reading as the lit last block; HUM and RAIN fill with their percent.
ColumnLayout {
    id: root

    readonly property var cur: WeatherState.current
    readonly property bool has: WeatherState.has_data && !!root.cur
    readonly property int aqi: WeatherState.aqi_now
    readonly property int alert_count: WeatherState.alerts.length
    readonly property color alert_color: root.alert_count > 0 ? WeatherState.alert_color(WeatherState.alerts[0].severity) : Style.text_muted
    // Each readout is [label, value, band, band color]; AQI drops out when there is no reading.
    readonly property var readouts: !root.has ? [] : [
        ["WIND", Math.round(root.cur.wind_speed) + " " + WeatherState.wind_unit().toUpperCase() + " " + WeatherState.compass_label(root.cur.wind_dir), "", Style.text_fg],
        ["UV", root.cur.uv_index.toFixed(1), WeatherState.uv_band(root.cur.uv_index).label.toUpperCase(), WeatherState.uv_color(root.cur.uv_index)]
    ].concat(root.aqi >= 0 ? [["AQI", String(root.aqi), WeatherState.aqi_band(root.aqi).label.toUpperCase(), WeatherState.aqi_color(root.aqi)]] : [])

    signal alert_clicked()

    component GaugeLabel: Text {
        color: Style.text_muted
        font.family: Style.font_family
        font.pixelSize: Style.fs(-5)
        font.letterSpacing: Style.label_spacing
    }

    component GaugeValue: Text {
        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        color: Style.text_fg
        font.family: Style.font_family
        font.pixelSize: Style.fs(-5)
    }

    spacing: 6

    Rectangle {
        visible: WeatherState.location_name !== ""
        Layout.fillWidth: true
        Layout.preferredHeight: strip_text.implicitHeight + 8
        color: Style.title_strip

        Text {
            id: strip_text
            anchors.left: parent.left
            anchors.right: alert_tag.visible ? alert_tag.left : parent.right
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: WeatherState.location_name.toUpperCase()
            color: Style.title_fg
            font.family: Style.font_family
            font.pixelSize: Style.fs(-4)
            font.letterSpacing: Style.label_spacing
        }

        Rectangle {
            id: alert_tag
            visible: root.alert_count > 0
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: tag_text.implicitWidth + 10
            height: tag_text.implicitHeight + 4
            color: Qt.alpha(root.alert_color, 0.12)
            border.width: 1
            border.color: root.alert_color

            Text {
                id: tag_text
                anchors.centerIn: parent
                text: root.alert_count + (root.alert_count === 1 ? " ALERT" : " ALERTS")
                color: root.alert_color
                font.family: Style.font_family
                font.pixelSize: Style.fs(-6)
                font.letterSpacing: Style.label_spacing
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.alert_clicked()
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: info.implicitHeight + 20
        color: "transparent"
        border.width: 1
        border.color: Style.frame_border_color

        ColumnLayout {
            id: info
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: Math.round(Style.px(52))
                    Layout.preferredHeight: Layout.preferredWidth
                    color: "transparent"
                    border.width: 1
                    border.color: Style.text_fg

                    WeatherIcon {
                        anchors.centerIn: parent
                        size: Math.round(parent.width * 0.7)
                        code: root.has ? root.cur.code : -1
                        is_day: root.has ? root.cur.is_day : true
                    }
                }

                Text {
                    text: root.has ? Math.round(root.cur.temp) + "°" + WeatherState.unit_symbol() : WeatherState.failed ? "n/a" : "--°"
                    color: root.has ? Style.text_strong : Style.text_dim
                    font.family: Style.title_font_family
                    font.pixelSize: Style.fs(14)
                    font.letterSpacing: 2
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.has ? root.cur.cond.toUpperCase() : WeatherState.loading ? "LOADING" : "NO DATA"
                        color: root.has || WeatherState.loading ? Style.text_fg : Theme.warning
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-3)
                        font.letterSpacing: Style.label_spacing
                    }

                    Text {
                        visible: root.has
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: "FEELS " + (root.has ? Math.round(root.cur.feels) + "°" : "")
                        color: Style.text_muted
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: Style.label_spacing
                    }
                }
            }

            // Wraps when a long band (AQI "UNHEALTHY FOR SENSITIVE GROUPS") does not fit on the line.
            Flow {
                visible: root.has
                Layout.fillWidth: true
                spacing: 18

                Repeater {
                    model: root.readouts

                    Row {
                        id: readout
                        required property var modelData
                        spacing: 4

                        Text {
                            text: readout.modelData[0]
                            color: Style.text_muted
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-5)
                            font.letterSpacing: Style.label_spacing
                        }

                        Text {
                            text: readout.modelData[1]
                            color: Style.text_fg
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-5)
                        }

                        Text {
                            visible: readout.modelData[2] !== ""
                            text: readout.modelData[2]
                            color: readout.modelData[3]
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-5)
                        }
                    }
                }
            }

            GridLayout {
                visible: WeatherState.has_vitals
                Layout.fillWidth: true
                columns: 4
                columnSpacing: 8
                rowSpacing: 4

                GaugeLabel {
                    text: "TEMP"
                }

                GaugeValue {
                    text: Math.round(WeatherState.today_low) + "°"
                    color: WeatherState.temp_color(WeatherState.today_low)
                }

                Gauge {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    mode: "blocks"
                    value: WeatherState.temp_range_pos
                    accent: WeatherState.has_vitals ? WeatherState.temp_color(root.cur.temp) : Style.text_primary
                    ink: Style.text_strong
                    mark_last: true
                }

                GaugeValue {
                    text: Math.round(WeatherState.today_high) + "°"
                    color: WeatherState.temp_color(WeatherState.today_high)
                }

                GaugeLabel {
                    text: "HUM"
                }

                // Only TEMP has a low end; the empty cell keeps every gauge starting at the same x.
                Item {}

                Gauge {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    mode: "blocks"
                    value: root.has ? root.cur.humidity / 100 : 0
                    accent: Style.pal.blue
                    ink: Style.text_strong
                }

                GaugeValue {
                    text: root.has ? root.cur.humidity + "%" : ""
                }

                GaugeLabel {
                    text: "RAIN"
                }

                Item {}

                Gauge {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    mode: "blocks"
                    value: WeatherState.today_pop / 100
                    accent: Theme.info
                    ink: Style.text_strong
                }

                GaugeValue {
                    text: WeatherState.today_pop + "%"
                }
            }

            Text {
                visible: WeatherState.stale || WeatherState.failed
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: (WeatherState.failed ? "NO DATA" : "STALE DATA") + (WeatherState.error ? ": " + WeatherState.error : "")
                color: Theme.warning
                font.family: Style.font_family
                font.pixelSize: Style.fs(-5)
            }
        }
    }
}
