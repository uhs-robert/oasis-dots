import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.weather
import qs.features.weather.views.shared

// The hours as outlined boxes with a vertical ladder each, and the cursor hour spelled out underneath.
// sub: 0 temp (feels outlined), 1 precip, 2 wind (gusts outlined), 3 UV, 4 humidity.
Item {
    id: root

    property int hour_cursor: 0
    property int sub: 0
    property var on_select: function (i) {}
    property real scroll_x: 0
    property var on_scroll: function (x) {}

    readonly property var sub_names: ["TEMP", "PRECIP", "WIND", "UV", "HUMID"]
    // The popup never clamps its cursor, so a refresh that drops an hour would leave it past the end.
    readonly property int cursor_index: Math.max(0, Math.min(WeatherState.hours.length - 1, root.hour_cursor))
    readonly property var row: WeatherState.hours[root.cursor_index]
    readonly property string amount_unit: WeatherState.metric ? " MM" : " IN"

    readonly property var range: {
        const hrs = WeatherState.hours;
        if (root.sub === 1 || root.sub === 4) return { lo: 0, hi: 100 };
        if (root.sub === 3) return { lo: 0, hi: 11 };
        if (root.sub === 2) return { lo: 0, hi: Math.max(10, ...hrs.map(h => h.wind_gusts)) };
        const values = hrs.map(h => h.temp).concat(hrs.map(h => h.feels));
        return values.length > 0 ? { lo: Math.min(...values), hi: Math.max(...values) } : { lo: 0, hi: 1 };
    }

    readonly property int first_shown: Math.round(root.scroll_x / track.hour_col_w)
    readonly property bool more_before: root.first_shown > 0
    readonly property bool more_after: root.first_shown + Math.round(track.width / track.hour_col_w) < WeatherState.hours.length

    function scroll_to_cursor() {
        track.scroll_to_cursor();
    }

    function request_scroll() {
        track.request_scroll();
    }

    function day_name(date) {
        return Qt.formatDate(new Date(date + "T00:00:00"), "ddd d").toUpperCase();
    }

    component Chevron: BenchText {
        size: 0
        color: Style.section_fg
        anchors.verticalCenter: parent.verticalCenter
    }

    component Detail: RowLayout {
        Layout.fillWidth: true
        spacing: 12
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        BenchRule {
            label: "HOURLY · " + root.sub_names[root.sub]
            swatch: root.sub === 0 ? "FEELS" : root.sub === 2 ? "GUST" : ""
            note: root.more_after ? "MORE ▶" : ""
        }

        Item {
            id: strip
            Layout.fillWidth: true
            Layout.fillHeight: true

            Chevron {
                anchors.left: parent.left
                text: root.more_before ? "‹" : ""
            }

            Chevron {
                anchors.right: parent.right
                text: root.more_after ? "›" : ""
            }

            // A whole number of columns, so that no box is ever cut in half at the edge.
            HourlyTrack {
                id: track
                width: Math.floor(strip.width / track.hour_col_w) * track.hour_col_w
                height: strip.height
                x: Math.round((strip.width - width) / 2)
                hour_cursor: root.cursor_index
                sub: root.sub
                on_select: i => root.on_select(i)
                scroll_x: root.scroll_x
                on_scroll: x => root.on_scroll(x)

                cell: Component {
                    BenchCell {
                        id: hour
                        required property var modelData
                        required property int index
                        readonly property var h: hour.modelData
                        readonly property real value: track.value_of(hour.h)

                        x: track.left_of(hour.index) + 2
                        width: track.hour_col_w - 4
                        height: track.height
                        selected: hour.index === root.cursor_index

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.on_select(hour.index)
                        }

                        // Only cells within a view width of the visible ones are filled: building all of them stalls the switch to
                        // Hourly. A jump fills its cells as it scrolls, so none is ever seen empty.
                        Loader {
                            anchors.fill: parent
                            active: Math.abs(hour.x - root.scroll_x - track.width / 2) < track.width * 1.5

                            sourceComponent: ColumnLayout {
                                id: body
                                anchors.fill: parent
                                anchors.margins: 5
                                anchors.leftMargin: 2
                                anchors.rightMargin: 2
                                spacing: 3

                                // The top cell lit for `v`, -1 for none; the fill and the gust outline both go through it. Temperature
                                // has no zero to stand on, so the coldest hour still takes a cell.
                                function cell_for(v) {
                                    return root.sub === 0 ? ladder.cell_of(v, root.range.lo, root.range.hi) : Math.round(Math.min(1, v / root.range.hi) * ladder.count) - 1;
                                }

                                BenchText {
                                    Layout.alignment: Qt.AlignHCenter
                                    size: 0
                                    text: root.sub === 0 ? Math.round(hour.value) + "°" : root.sub === 3 ? hour.value.toFixed(1) : Math.round(hour.value) + (root.sub === 2 ? "" : "%")
                                }

                                BenchLadder {
                                    id: ladder
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.fillHeight: true
                                    implicitWidth: 32
                                    count: 11
                                    last_lit: body.cell_for(hour.value)
                                    hot: true
                                    mark: root.sub === 0 ? body.cell_for(hour.h.feels) : root.sub === 2 ? body.cell_for(hour.h.wind_gusts) : -1
                                    on_color: root.sub === 1 ? Style.pal.info : root.sub === 3 ? WeatherState.uv_color(hour.value) : Style.meter_on
                                }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: Style.px(22)

                                    WeatherIcon {
                                        visible: root.sub !== 1 && root.sub !== 2
                                        anchors.centerIn: parent
                                        size: Style.px(26)
                                        code: hour.h.code
                                        is_day: hour.h.is_day
                                    }

                                    BenchText {
                                        visible: root.sub === 1 || root.sub === 2
                                        anchors.centerIn: parent
                                        size: -5
                                        text: root.sub === 2 ? "▲" : hour.h.precip.toFixed(hour.h.precip < 10 ? 2 : 1)
                                        rotation: root.sub === 2 ? hour.h.wind_dir : 0
                                        color: root.sub === 2 ? Style.text_fg : Style.text_dim
                                    }
                                }

                                // Midnight is labelled with the day it starts, which is where the hours change day.
                                BenchText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: hour.h.hour === 0 ? Qt.formatDate(new Date(hour.h.date + "T00:00:00"), "ddd").toUpperCase() : WeatherState.format_hour(new Date(hour.h.dt)).toUpperCase()
                                    color: hour.selected ? Style.text_accent : hour.h.hour === 0 ? Style.section_fg : Style.text_muted
                                }
                            }
                        }
                    }
                }
            }
        }

        BenchRule {
            label: root.row ? WeatherState.format_hour(new Date(root.row.dt)).toUpperCase() + " · " + root.day_name(root.row.date) : ""
        }

        Detail {
            BenchText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: root.row ? root.row.cond.toUpperCase() : ""
            }

            BenchText {
                text: root.row ? Math.round(root.row.temp) + "°" + WeatherState.unit_symbol() : ""
            }

            BenchText {
                text: root.row ? "FEELS " + Math.round(root.row.feels) + "°" : ""
            }

            BenchText {
                text: root.row ? "POP " + root.row.pop + "%" : ""
            }

            BenchText {
                text: root.row ? root.row.precip.toFixed(2) + root.amount_unit : ""
            }
        }

        Detail {
            BenchText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: Style.text_dim
                text: root.row ? ["WIND " + Math.round(root.row.wind_speed) + " " + WeatherState.wind_unit().toUpperCase() + " " + WeatherState.compass_label(root.row.wind_dir), "GUST " + Math.round(root.row.wind_gusts), "UV " + root.row.uv_index.toFixed(1), "HUM " + root.row.humidity + "%"].join(" · ") : ""
            }
        }
    }
}
