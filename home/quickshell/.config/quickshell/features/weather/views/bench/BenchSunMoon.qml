import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.theme
import qs.features.weather

// Daily's Sun & Moon: the days as a strip of boxes over cells for sunrise, sunset, day length and the moon.
Item {
    id: root

    property int day_cursor: 0
    property int first_day: 0
    property int day_span: 5
    property var on_select: function (i) {}

    readonly property int cursor_index: Math.max(0, Math.min(WeatherState.days.length - 1, root.day_cursor))
    readonly property var day: WeatherState.days[root.cursor_index]
    readonly property bool is_today: root.cursor_index === 0
    readonly property var moon_times: root.day ? WeatherState.moon_times_for_date(root.day.date) : ({ rise: null, set: null })
    readonly property real moon_phase: root.day ? WeatherState.moon_phase_for_date(root.day.date) : 0

    readonly property int sunrise_min: root.minutes_of(root.day ? root.day.sunrise : "")
    readonly property int sunset_min: root.minutes_of(root.day ? root.day.sunset : "")
    readonly property bool has_sun: root.sunrise_min >= 0 && root.sunset_min > root.sunrise_min
    readonly property int daylight_min: root.has_sun ? root.sunset_min - root.sunrise_min : 0
    // Share of today's daylight already gone, -1 outside it; reading clock.date re-evaluates it each minute.
    readonly property real sun_gone: {
        clock.date;
        if (!root.is_today || !root.has_sun) return -1;
        const loc = WeatherState.location_now();
        const now = loc.getUTCHours() * 60 + loc.getUTCMinutes();
        return now < root.sunrise_min || now > root.sunset_min ? -1 : (now - root.sunrise_min) / root.daylight_min;
    }

    function minutes_of(hm) {
        const m = /^(\d{1,2}):(\d{2})$/.exec(hm || "");
        return m ? parseInt(m[1], 10) * 60 + parseInt(m[2], 10) : -1;
    }

    function clock_text(hm) {
        return (WeatherState.fmt_hm(hm) || "—").toUpperCase();
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    component SunCell: BenchCell {
        id: sun_cell
        property string label: ""
        property string value: ""

        Layout.fillWidth: true
        Layout.preferredWidth: 0
        implicitHeight: sun_col.implicitHeight + 12

        Column {
            id: sun_col
            x: 9
            anchors.verticalCenter: parent.verticalCenter

            BenchText {
                text: sun_cell.label
                color: Style.text_muted
            }

            BenchText {
                size: 8
                text: sun_cell.value
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: WeatherState.days.slice(root.first_day, root.first_day + root.day_span)

                BenchCell {
                    id: slot
                    required property var modelData
                    required property int index
                    readonly property int day_index: root.first_day + slot.index

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    implicitHeight: slot_col.implicitHeight + 8
                    selected: slot.day_index === root.cursor_index

                    Column {
                        id: slot_col
                        anchors.centerIn: parent

                        BenchText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: slot.modelData.weekday.toUpperCase()
                            color: slot.selected ? Style.text_accent : Style.text_muted
                        }

                        BenchText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            size: -6
                            text: slot.modelData.date.substr(5).replace("-", "/")
                            color: Style.text_dim
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.on_select(slot.day_index)
                    }
                }
            }
        }

        BenchRule {
            label: "SUN"
            note: root.day ? Qt.formatDate(new Date(root.day.date + "T00:00:00"), "MMM d").toUpperCase() : ""
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            SunCell {
                label: "SUNRISE"
                value: root.clock_text(root.day ? root.day.sunrise : "")
            }

            SunCell {
                label: "SUNSET"
                value: root.clock_text(root.day ? root.day.sunset : "")
            }
        }

        BenchCell {
            Layout.fillWidth: true
            implicitHeight: length_col.implicitHeight + 14

            ColumnLayout {
                id: length_col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true

                    BenchText {
                        Layout.fillWidth: true
                        text: "DAY LENGTH"
                        color: Style.text_muted
                    }

                    BenchText {
                        size: 0
                        text: root.has_sun ? Math.floor(root.daylight_min / 60) + "H " + (root.daylight_min % 60) + "M" : "--"
                    }
                }

                // Today the meter runs from sunrise to sunset; another day it shows daylight out of 24 hours.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    BenchLadder {
                        Layout.fillWidth: true
                        implicitHeight: 12
                        vertical: false
                        count: 24
                        hot: root.sun_gone >= 0
                        last_lit: root.is_today ? (root.sun_gone >= 0 ? cell_of(root.sun_gone, 0, 1) : -1) : Math.round(root.daylight_min / 60) - 1
                        on_color: Style.text_accent
                    }

                    BenchText {
                        text: !root.is_today ? "OF 24H" : root.sun_gone >= 0 ? "SUN " + Math.round(root.sun_gone * 100) + "%" : root.has_sun ? "NIGHT" : "--"
                    }
                }
            }
        }

        BenchRule {
            label: "MOON"
        }

        BenchCell {
            Layout.fillWidth: true
            Layout.fillHeight: true

            RowLayout {
                anchors.fill: parent
                anchors.margins: 9
                spacing: 14

                Image {
                    readonly property int side: Style.px(54)
                    Layout.preferredWidth: side
                    Layout.preferredHeight: side
                    sourceSize.width: side * 2
                    sourceSize.height: side * 2
                    source: WeatherState.moon_icon_source(root.moon_phase)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 2

                    BenchText {
                        Layout.fillWidth: true
                        size: 0
                        elide: Text.ElideRight
                        text: WeatherState.moon_name(root.moon_phase).toUpperCase()
                        color: Style.text_accent
                    }

                    BenchText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: "RISE " + (root.moon_times.rise || "--").toUpperCase() + " · SET " + (root.moon_times.set || "--").toUpperCase()
                    }

                    BenchText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.day ? "FULL MOON " + WeatherState.next_full_moon_label(root.day.date).toUpperCase() : ""
                        color: Style.text_dim
                    }
                }
            }
        }
    }
}
