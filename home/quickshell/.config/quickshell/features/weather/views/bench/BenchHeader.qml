import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.keys
import qs.features.weather
import qs.features.weather.views.shared

// Bench's header above every tab: NOW, WIND and AIR readout cells, then a one-line strip while alerts are active.
ColumnLayout {
    id: root

    readonly property var cur: WeatherState.current
    readonly property bool has: WeatherState.has_data && !!root.cur
    readonly property int aqi: WeatherState.aqi_now
    readonly property var alerts: WeatherState.alerts
    readonly property color alert_color: root.alerts.length > 0 ? WeatherState.alert_color(root.alerts[0].severity) : Style.text_muted
    // The two long AQI bands have no room in a third of the popup.
    readonly property var short_bands: ({ "Unhealthy for Sensitive Groups": "Sensitive", "Very Unhealthy": "V.Unhealthy" })

    signal alert_clicked()

    function aqi_text() {
        if (root.aqi < 0) return WeatherState.aq_loading ? "LOADING" : "UNAVAILABLE";
        const label = WeatherState.aqi_band(root.aqi).label;
        return (root.short_bands[label] || label).toUpperCase();
    }

    spacing: 8

    component Reading: BenchCell {
        id: reading
        default property alias body: reading_col.data

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 0
        Layout.minimumWidth: 0
        implicitHeight: reading_col.implicitHeight + 14

        ColumnLayout {
            id: reading_col
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            anchors.topMargin: 7
            anchors.bottomMargin: 7
            spacing: 2
        }
    }

    component Heading: RowLayout {
        id: heading
        property string text: ""

        Layout.fillWidth: true
        Layout.preferredHeight: Style.px(21)

        BenchText {
            Layout.fillWidth: true
            text: heading.text
            color: Style.text_muted
        }
    }

    component Big: RowLayout {
        id: big
        property string value: ""
        property string unit: ""
        property color value_color: Style.text_fg

        spacing: 4

        BenchText {
            Layout.alignment: Qt.AlignBaseline
            text: big.value
            color: big.value_color
            font.family: Style.number_font
            font.pixelSize: Style.fs(10)
        }

        BenchText {
            Layout.alignment: Qt.AlignBaseline
            text: big.unit
            color: Style.text_muted
        }
    }

    component Line: BenchText {
        Layout.fillWidth: true
        elide: Text.ElideRight
    }

    component Gauge: RowLayout {
        id: gauge
        property string label: ""
        property real value: 0
        property string text: ""

        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 6

        BenchText {
            text: gauge.label
            color: Style.text_muted
        }

        BenchLadder {
            Layout.fillWidth: true
            implicitHeight: 10
            vertical: false
            count: 6
            last_lit: Math.round(gauge.value * 6) - 1
        }

        BenchText {
            text: gauge.text
        }
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: cells.implicitHeight

        RowLayout {
            id: cells
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 6
            opacity: root.has ? 1 : 0

            Reading {
                Layout.fillWidth: false
                Layout.preferredWidth: Math.round(cells.width * 0.4)

                Heading {
                    text: "NOW"

                    WeatherIcon {
                        size: Style.px(28)
                        code: root.has ? root.cur.code : -1
                        is_day: root.has ? root.cur.is_day : true
                    }
                }

                Big {
                    value: root.has ? String(Math.round(root.cur.temp)) : "--"
                    unit: "°" + WeatherState.unit_symbol()
                }

                Line {
                    text: root.has ? root.cur.cond.toUpperCase() : ""
                }

                Line {
                    text: root.has ? "FEELS " + Math.round(root.cur.feels) + "° · DEW " + Math.round(root.cur.dew_point) + "°" : ""
                    color: Style.text_dim
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 6

                    BenchText {
                        text: Math.round(WeatherState.today_low)
                    }

                    BenchLadder {
                        Layout.fillWidth: true
                        implicitHeight: 10
                        vertical: false
                        hot: true
                        last_lit: cell_of(WeatherState.temp_range_pos, 0, 1)
                    }

                    BenchText {
                        text: Math.round(WeatherState.today_high)
                        color: Style.text_accent
                    }
                }
            }

            Reading {
                Heading {
                    text: "WIND"
                }

                Big {
                    value: root.has ? String(Math.round(root.cur.wind_speed)) : "--"
                    unit: WeatherState.wind_unit().toUpperCase()
                }

                Line {
                    text: root.has ? WeatherState.compass_label(root.cur.wind_dir) + " · GUST " + Math.round(root.cur.wind_gusts) : ""
                }

                Line {
                    text: root.has ? WeatherState.pressure_display(root.cur.pressure).toUpperCase() : ""
                    color: Style.text_dim
                }

                Gauge {
                    label: "HUM"
                    value: root.has ? root.cur.humidity / 100 : 0
                    text: root.has ? root.cur.humidity + "%" : ""
                }
            }

            Reading {
                Heading {
                    text: "AIR"
                }

                Big {
                    value: root.aqi >= 0 ? String(root.aqi) : "--"
                    unit: "AQI"
                    value_color: root.aqi >= 0 ? WeatherState.aqi_color(root.aqi) : Style.text_dim
                }

                Line {
                    text: root.aqi_text()
                    color: root.aqi >= 0 ? WeatherState.aqi_color(root.aqi) : Style.text_dim
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    BenchText {
                        text: root.has ? "UV " + root.cur.uv_index.toFixed(1) : ""
                        color: Style.text_dim
                    }

                    Line {
                        text: root.has ? WeatherState.uv_band(root.cur.uv_index).short : ""
                        color: root.has ? WeatherState.uv_color(root.cur.uv_index) : Style.text_dim
                    }
                }

                Gauge {
                    label: "RAIN"
                    value: WeatherState.today_pop / 100
                    text: WeatherState.today_pop + "%"
                }
            }
        }

        BenchCell {
            visible: !root.has
            anchors.fill: parent

            BenchText {
                anchors.centerIn: parent
                size: 0
                text: WeatherState.loading ? "LOADING" + (Style.caret_phase ? "_" : " ") : "NO REPORT AVAILABLE"
                color: Style.text_muted
            }
        }
    }

    Rectangle {
        visible: root.alerts.length > 0
        Layout.fillWidth: true
        implicitHeight: strip.implicitHeight + 6
        radius: Style.radius(3)
        color: Qt.alpha(root.alert_color, 0.08)
        border.width: 1
        border.color: Qt.alpha(root.alert_color, 0.7)

        RowLayout {
            id: strip
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 9
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            BenchText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                size: -2
                elide: Text.ElideRight
                text: root.alerts.length > 0 ? "! " + root.alerts[0].event.toUpperCase() : ""
                color: root.alert_color
            }

            BenchText {
                visible: root.alerts.length > 1
                text: "+" + (root.alerts.length - 1)
                color: root.alert_color
            }

            BenchText {
                visible: text !== ""
                text: root.alerts.length > 0 ? WeatherState.fmt_until(root.alerts[0].ends).toUpperCase() : ""
                color: root.alert_color
            }

            KeyBadge {
                key: "a"
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.alert_clicked()
        }
    }
}
