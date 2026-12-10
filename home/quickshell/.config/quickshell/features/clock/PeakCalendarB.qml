pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.audio
import qs.features.popups.frames
import "PeakCalendar.js" as Pc

// TEMP(calendar-compare): calendar B, the wide layout. The left column holds the clock head and the agenda rows, the
// right column a boxed month grid with one small block per event in each cell. At day level the right column swaps to
// the detail box and the action buttons, so the popup keeps its size. A view over ClockPopup's state (`popup`); the title
// strip is the frame's, and there are no ticks.
Item {
    id: root

    property var popup: null
    readonly property bool day_level: root.popup.day_level
    readonly property int agenda_rows: 5
    readonly property int day_count: root.popup.day_events.length
    readonly property int first_row: root.day_level ? Pc.window_start(root.popup.event_index, root.day_count, root.agenda_rows) : 0
    readonly property real row_height: Math.round(Style.px(30))

    implicitHeight: Math.round(Style.px(450))

    RowLayout {
        anchors.fill: parent
        spacing: Math.round(Style.px(18))

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 9
            spacing: Math.round(Style.px(10))

            PeakClockHead {
                Layout.fillWidth: true
                popup: root.popup
            }

            PeakSectionLabel {
                label: Qt.formatDate(root.popup.selected, "ddd MMM d") + " / " + root.day_count + (root.day_count === 1 ? " event" : " events") + (CalendarState.error !== "" ? " / sync error" : "")
            }

            // Five rows always, so the column keeps one height whatever the day holds.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.agenda_rows * root.row_height

                Text {
                    visible: root.day_count === 0
                    text: !root.popup.agenda_on ? "CALENDAR NOT SET UP" : CalendarState.is_synced(root.popup.selected) ? "NO EVENTS" : "NOT SYNCED"
                    color: Style.text_dim
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-3)
                    font.letterSpacing: 2
                }

                Repeater {
                    model: root.popup.day_events.slice(root.first_row, root.first_row + root.agenda_rows)

                    Item {
                        id: row
                        required property var modelData
                        required property int index

                        readonly property int event_number: root.first_row + row.index
                        readonly property bool chosen: root.day_level && row.event_number === root.popup.event_index
                        readonly property bool live: CalendarState.is_live(row.modelData)
                        readonly property bool inverted: row.chosen && Style.selection_inverse

                        y: row.index * root.row_height
                        width: parent.width
                        height: root.row_height

                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: 1
                            anchors.bottomMargin: 1
                            visible: row.chosen
                            color: Style.selection_bg
                            border.width: 1
                            border.color: Style.text_accent
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Math.round(Style.px(8))
                            anchors.rightMargin: Math.round(Style.px(8))
                            spacing: Math.round(Style.px(12))

                            Text {
                                Layout.preferredWidth: Math.round(Style.px(52))
                                text: row.modelData.all_day ? "ALL DAY" : TimeFormat.format(Timezones.shift(new Date(row.modelData.start_ms)))
                                color: row.inverted ? Style.selection_fg : row.live ? Style.pal.today : Style.text_muted
                                font.family: Style.number_font
                                font.pixelSize: Style.fs(-3)
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                text: row.modelData.title
                                color: row.inverted ? Style.selection_fg : row.chosen || row.live ? Style.text_fg : Style.text_muted
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-1)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.popup.pick_event(row.event_number);
                                ThemeAudio.play("cursor");
                            }
                        }
                    }
                }
            }

            Text {
                visible: root.day_count > root.first_row + root.agenda_rows
                text: "+" + (root.day_count - root.first_row - root.agenda_rows) + " MORE"
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-5)
                font.letterSpacing: 1
            }

            Item { Layout.fillHeight: true }
        }

        // Month level: the boxed month grid.
        ColumnLayout {
            visible: !root.day_level
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 11
            spacing: Math.round(Style.px(6))

            Text {
                text: Qt.formatDate(new Date(root.popup.view_year, root.popup.view_month, 1), "MMMM yyyy").toUpperCase()
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: 2
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(Style.px(4))

                Repeater {
                    model: root.popup.weekday_headers

                    Text {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.toUpperCase()
                        color: Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: 1
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7
                columnSpacing: Math.round(Style.px(4))
                rowSpacing: Math.round(Style.px(4))

                Repeater {
                    model: root.popup.weeks.reduce((all, week) => all.concat(week.days), [])

                    Item {
                        id: cell
                        required property var modelData

                        readonly property bool in_month: cell.modelData.getMonth() === root.popup.view_month
                        readonly property bool chosen: root.popup.is_same_day(cell.modelData, root.popup.selected)
                        readonly property bool is_today: root.popup.is_same_day(cell.modelData, root.popup.today)
                        readonly property bool inverted: cell.chosen && Style.selection_inverse
                        readonly property int event_count: root.popup.agenda_on ? CalendarState.events_on(cell.modelData).length : 0
                        readonly property bool synced: CalendarState.is_synced(cell.modelData)

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                        opacity: cell.synced ? 1 : 0.4

                        Rectangle {
                            anchors.fill: parent
                            color: cell.chosen ? Style.selection_bg : "transparent"
                            border.width: 1
                            border.color: cell.chosen ? Style.text_accent : Qt.alpha(Style.text_fg, cell.in_month ? 0.4 : 0.18)
                        }

                        Text {
                            x: Math.round(Style.px(6))
                            y: Math.round(Style.px(4))
                            text: cell.modelData.getDate()
                            color: cell.inverted ? Style.selection_fg : cell.is_today ? Style.pal.today : cell.in_month ? Style.text_fg : Style.text_muted
                            font.family: Style.number_font
                            font.pixelSize: Style.fs(-2)
                        }

                        // One small block per event, up to five, along the cell's foot.
                        Row {
                            x: Math.round(Style.px(6))
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Math.round(Style.px(5))
                            spacing: 2

                            Repeater {
                                model: Math.min(5, cell.event_count)

                                Rectangle {
                                    width: Math.round(Style.px(5))
                                    height: Math.round(Style.px(5))
                                    color: cell.inverted ? Style.selection_fg : Style.text_accent
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.popup.select_day(cell.modelData);
                                if (root.popup.agenda_on) root.popup.enter_day();
                                ThemeAudio.play("cursor");
                            }
                        }
                    }
                }
            }
        }

        // Day level: the detail box and the action buttons.
        ColumnLayout {
            visible: root.day_level
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 11
            spacing: Math.round(Style.px(10))

            PeakSectionLabel {
                label: "Event"
            }

            PeakDayDetail {
                visible: root.popup.chosen_event !== null
                Layout.fillWidth: true
                popup: root.popup
            }

            Item { Layout.fillHeight: true }
        }
    }
}
