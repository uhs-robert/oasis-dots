import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.core
import qs.theme
import qs.features.clock
import qs.features.weather
import "../../Astro.js" as Astro
import "ReticleDetail.js" as Detail

// Daily's Sun & Moon sub-view in Reticle: a five-day strip, one 24-hour timeline holding the sun and moon rows with a
// now marker (today only) and a three-hour axis, a line with the phase, day length and next full moon, and a row of
// the eight phases with the selected day's boxed. WeatherState.moon_times_for_date returns formatted strings, so the
// moon's rise and set are read from Astro here as instants and placed on the track.
Item {
    id: root

    property int day_cursor: 0
    property int first_day: 0
    property int day_span: 5
    property var on_select: function (i) {}

    readonly property var day: WeatherState.days[Math.max(0, Math.min(WeatherState.days.length - 1, root.day_cursor))]
    readonly property bool is_today: root.day_cursor === 0
    readonly property real moon_phase: root.day ? WeatherState.moon_phase_for_date(root.day.date) : 0
    readonly property int phase_at: Detail.phase_index(root.moon_phase)
    readonly property real midnight_ms: root.day ? WeatherState.local_midnight_ms(root.day.date) : 0

    // Re-read each minute so the marker moves while the popup stays open. The timer is off on battery, so the clock
    // is also read when today is selected and when the timer starts, or the marker would keep an old hour.
    property real now_ms: Date.now()
    onIs_todayChanged: if (root.is_today) root.now_ms = Date.now()
    readonly property real now_minutes: root.is_today && root.day ? Detail.minutes_since(root.now_ms, root.midnight_ms) : -1

    readonly property var moon: {
        if (!root.day || (WeatherState.lat === 0 && WeatherState.lon === 0)) return { rise: null, set: null, up: false, down: false };
        const t = Astro.moon_times(new Date(root.midnight_ms), WeatherState.lat, WeatherState.lon);
        return {
            rise: t.rise ? Detail.minutes_since(t.rise.getTime(), root.midnight_ms) : null,
            set: t.set ? Detail.minutes_since(t.set.getTime(), root.midnight_ms) : null,
            up: !!t.alwaysUp,
            down: !!t.alwaysDown
        };
    }
    readonly property var sun_segments: root.day ? Detail.up_segments(Detail.hm_minutes(root.day.sunrise), Detail.hm_minutes(root.day.sunset), false, false) : []
    readonly property var moon_segments: Detail.up_segments(root.moon.rise, root.moon.set, root.moon.up, root.moon.down)

    function clock_at(minutes) {
        return minutes === null ? "—" : TimeFormat.clock_of(Math.floor(minutes / 60) % 24, Math.floor(minutes % 60)).toUpperCase();
    }

    function rise_set_text(rise, set) {
        return "RISE " + root.clock_at(rise) + "  →  SET " + root.clock_at(set);
    }

    Timer {
        interval: 60000
        running: PowerSource.on_ac && root.visible && root.is_today
        repeat: true
        onRunningChanged: if (running) root.now_ms = Date.now()
        onTriggered: root.now_ms = Date.now()
    }

    component Caption: Text {
        color: Style.text_muted
        font.family: Style.font_family
        font.pixelSize: Style.fs(-5)
        font.letterSpacing: Style.label_spacing
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: WeatherState.days.slice(root.first_day, root.first_day + root.day_span)

                Rectangle {
                    id: day_cell
                    required property var modelData
                    required property int index
                    readonly property int day_index: root.first_day + day_cell.index
                    readonly property bool selected: day_cell.day_index === root.day_cursor

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    implicitHeight: day_column.implicitHeight + 12
                    color: day_cell.selected ? Style.selection_bg : "transparent"
                    border.width: 1
                    border.color: day_cell.selected ? Style.selection_border : Style.frame_border_color

                    ColumnLayout {
                        id: day_column
                        anchors.centerIn: parent
                        width: parent.width - 6
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: day_cell.day_index === 0 ? "TODAY" : day_cell.modelData.weekday.toUpperCase()
                            color: day_cell.selected ? Style.text_primary : Style.text_muted
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-5)
                            font.letterSpacing: Style.label_spacing
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: WeatherState.fmt_hm(day_cell.modelData.sunrise) || "—"
                            color: Style.text_fg
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-4)
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: WeatherState.fmt_hm(day_cell.modelData.sunset) || "—"
                            color: Style.text_dim
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-4)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.on_select(day_cell.day_index)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "transparent"
            border.width: 1
            border.color: Style.frame_border_color

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Caption { text: "SUN" }
                    Text {
                        text: root.rise_set_text(Detail.hm_minutes(root.day ? root.day.sunrise : ""), Detail.hm_minutes(root.day ? root.day.sunset : ""))
                        color: Style.text_fg
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-4)
                    }
                }

                ReticleTrack {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(Style.px(22))
                    segments: root.sun_segments
                    now_minutes: root.now_minutes
                    accent: Style.pal.yellow
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 12
                    Caption { text: "MOON" }
                    Text {
                        text: root.moon.up ? "UP ALL DAY" : root.moon.down ? "DOWN ALL DAY" : root.rise_set_text(root.moon.rise, root.moon.set)
                        color: Style.text_fg
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-4)
                    }
                }

                ReticleTrack {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(Style.px(22))
                    segments: root.moon_segments
                    now_minutes: root.now_minutes
                    accent: Style.pal.blue
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Repeater {
                        model: Detail.axis_hours()

                        Caption {
                            required property int modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            // "3am" and "12pm" shortened to "3A" and "12P"; 24-hour mode prints "03".
                            text: TimeFormat.hour_of(modelData).toUpperCase().replace(/M$/, "")
                            font.pixelSize: Style.fs(-6)
                            color: Style.text_dim
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Style.frame_border_color
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: WeatherState.moon_name(root.moon_phase)
                    color: Style.text_fg
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-3)
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Caption {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: "DAY LENGTH " + Detail.day_length(root.day ? root.day.sunrise : "", root.day ? root.day.sunset : "").toUpperCase()
                    }
                    Caption {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: "FULL MOON " + (root.day ? WeatherState.next_full_moon_label(root.day.date).toUpperCase() : "")
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: Detail.phase_labels

                Rectangle {
                    id: phase_cell
                    required property string modelData
                    required property int index
                    readonly property bool selected: phase_cell.index === root.phase_at

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    implicitHeight: phase_column.implicitHeight + 10
                    color: phase_cell.selected ? Style.selection_bg : "transparent"
                    border.width: 1
                    border.color: phase_cell.selected ? Style.selection_border : Style.frame_border_color

                    ColumnLayout {
                        id: phase_column
                        anchors.centerIn: parent
                        spacing: 2

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: Math.round(Style.px(26))
                            Layout.preferredHeight: Math.round(Style.px(26))

                            Image {
                                id: phase_icon
                                anchors.fill: parent
                                visible: Style.weather_icon_tint.a === 0
                                // The icon for the middle of the phase's eighth, so each cell shows its own phase.
                                source: WeatherState.moon_icon_source(phase_cell.index / 8)
                                sourceSize.width: 64
                                sourceSize.height: 64
                                smooth: true
                            }

                            MultiEffect {
                                anchors.fill: parent
                                visible: Style.weather_icon_tint.a > 0
                                source: phase_icon
                                colorization: 1
                                colorizationColor: Style.weather_icon_tint
                            }
                        }

                        Caption {
                            Layout.alignment: Qt.AlignHCenter
                            text: phase_cell.modelData
                            font.pixelSize: Style.fs(-7)
                            font.letterSpacing: 0
                            color: phase_cell.selected ? Style.text_primary : Style.text_dim
                        }
                    }
                }
            }
        }
    }
}
