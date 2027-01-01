import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.weather

// Hourly's Air: current AQI and pollutant cells over 24 one-column ladders. h/l move the hour cursor.
Item {
    id: root

    property int hour_cursor: 0
    property var on_select: function (i) {}

    readonly property var slice: WeatherState.aq_hours.slice(0, 24)
    // The cursor is shared with the longer hourly range, so it is clamped to these 24 hours.
    readonly property int cursor_index: Math.max(0, Math.min(root.slice.length - 1, root.hour_cursor))
    readonly property var row: root.slice[root.cursor_index]
    readonly property var current: WeatherState.aq_current
    readonly property bool ready: WeatherState.aq_has_data && !!root.current
    // Tops out at AQI 100 so a clean day still reads low, and grows only for worse air.
    readonly property real full_scale: Math.max(100, ...root.slice.map(r => r.aqi))

    // A missing current AQI is -1, which aqi_band would call Good.
    readonly property bool has_aqi: !!root.current && root.current.aqi >= 0

    function reading(key) {
        const missing = root.current && root.current.missing && root.current.missing.includes(key);
        return !root.current || missing || root.current[key] === null ? "--" : root.current[key].toFixed(1);
    }

    component Pollutant: BenchCell {
        id: pollutant
        property string label: ""
        property string value: ""

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 0

        Column {
            x: 7
            anchors.verticalCenter: parent.verticalCenter

            BenchText {
                text: pollutant.label
                color: Style.text_muted
            }

            BenchText {
                size: 4
                text: pollutant.value
            }

            BenchText {
                size: -6
                text: "UG/M3"
                color: Style.text_dim
            }
        }
    }

    BenchCell {
        visible: !root.ready
        anchors.fill: parent

        BenchText {
            anchors.centerIn: parent
            size: 0
            text: WeatherState.aq_loading ? "LOADING" + (Style.caret_phase ? "_" : " ") : "AIR QUALITY UNAVAILABLE"
            color: Style.text_muted
        }
    }

    ColumnLayout {
        anchors.fill: parent
        visible: root.ready
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: Style.px(76)
            spacing: 5

            BenchCell {
                Layout.preferredWidth: Math.round(root.width * 0.36)
                Layout.fillHeight: true

                Column {
                    x: 9
                    width: parent.width - 18
                    anchors.verticalCenter: parent.verticalCenter

                    BenchText {
                        text: "AQI NOW"
                        color: Style.text_muted
                    }

                    BenchText {
                        size: 8
                        text: root.has_aqi ? root.current.aqi : "--"
                        color: root.has_aqi ? WeatherState.aqi_color(root.current.aqi) : Style.text_dim
                    }

                    BenchText {
                        width: parent.width
                        size: -6
                        elide: Text.ElideRight
                        text: root.has_aqi ? WeatherState.aqi_band(root.current.aqi).label.toUpperCase() : "NO DATA"
                        color: root.has_aqi ? WeatherState.aqi_color(root.current.aqi) : Style.text_dim
                    }
                }
            }

            Pollutant {
                label: "PM2.5"
                value: root.reading("pm25")
            }

            Pollutant {
                label: "PM10"
                value: root.reading("pm10")
            }

            Pollutant {
                label: "OZONE"
                value: root.reading("ozone")
            }
        }

        BenchRule {
            label: "AQI · 24H"
        }

        Row {
            id: bars
            Layout.fillWidth: true
            Layout.fillHeight: true

            Repeater {
                model: root.slice

                Item {
                    id: column
                    required property var modelData
                    required property int index

                    width: bars.width / root.slice.length
                    height: bars.height

                    BenchCell {
                        anchors.fill: parent
                        visible: column.index === root.cursor_index
                        selected: true
                    }

                    BenchLadder {
                        anchors.fill: parent
                        anchors.margins: 3
                        count: 12
                        last_lit: Math.max(0, Math.round(column.modelData.aqi / root.full_scale * count) - 1)
                        on_color: WeatherState.aqi_color(column.modelData.aqi)
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.on_select(column.index)
                    }
                }
            }
        }

        // Every sixth hour is named under its column; the cursor hour is in the readout below.
        Item {
            Layout.fillWidth: true
            implicitHeight: axis_metrics.height

            FontMetrics {
                id: axis_metrics
                font.family: Style.font_family
                font.pixelSize: Style.fs(-5)
            }

            Repeater {
                model: root.slice

                BenchText {
                    required property var modelData
                    required property int index

                    visible: index % 6 === 0
                    x: index * bars.width / root.slice.length
                    size: -5
                    text: WeatherState.format_hour(new Date(modelData.dt)).toUpperCase()
                    color: Style.text_muted
                }
            }
        }

        BenchText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.row ? WeatherState.format_hour(new Date(root.row.dt)).toUpperCase() + " · AQI " + root.row.aqi + " · " + WeatherState.aqi_band(root.row.aqi).label.toUpperCase() : ""
            color: root.row ? WeatherState.aqi_color(root.row.aqi) : Style.text_fg
        }
    }
}
