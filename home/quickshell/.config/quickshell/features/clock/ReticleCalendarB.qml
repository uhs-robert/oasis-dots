pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.audio
import qs.features.popups.frames
import qs.ui.grid

// The Reticle calendar, a wide layout. The left column holds the clock head and the agenda rows, the
// right column a boxed month grid with one small block per event in each cell. At day level the rows give way to the
// chosen event's details and the month grid to the day's timeline, so the popup keeps its size. A view over ClockPopup's
// state (`popup`); the title strip is the frame's, and there are no ticks.
Item {
    id: root

    property var popup: null
    readonly property bool day_level: root.popup.day_level
    readonly property int agenda_rows: 5
    readonly property int day_count: root.popup.day_events.length
    readonly property real row_height: Math.round(Style.px(30))

    // Taller only where the day level's left column needs it, as at a large text size.
    implicitHeight: Math.max(Math.round(Style.px(450)), root.day_level ? Math.ceil(left_column.implicitHeight + detail.spare_height) : 0)

    RowLayout {
        anchors.fill: parent
        spacing: Math.round(Style.px(18))

        ColumnLayout {
            id: left_column
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 9
            spacing: Math.round(Style.px(10))

            ReticleClockHead {
                Layout.fillWidth: true
                popup: root.popup
            }

            ReticleSectionLabel {
                visible: !root.day_level
                in_grid: true
                label: Qt.formatDate(root.popup.selected, "ddd MMM d") + " / " + root.day_count + (root.day_count === 1 ? " event" : " events") + (CalendarState.error !== "" ? " / sync error" : "")
            }

            // Five rows always, so the column keeps one height whatever the day holds.
            Item {
                visible: !root.day_level
                Layout.fillWidth: true
                Layout.preferredHeight: root.agenda_rows * root.row_height

                Text {
                    visible: root.day_count === 0
                    text: Style.grid_sub_cased(!root.popup.agenda_on ? "Calendar not set up" : CalendarState.is_synced(root.popup.selected) ? "No events" : "Not synced")
                    color: Style.text_dim
                    font.family: Style.grid_label_font
                    font.pixelSize: Style.fs(-3)
                    font.letterSpacing: Style.grid_sub_tracking
                }

                Repeater {
                    model: root.popup.day_events.slice(0, root.agenda_rows)

                    Item {
                        id: row
                        required property var modelData
                        required property int index

                        readonly property bool live: CalendarState.is_live(row.modelData)

                        y: row.index * root.row_height
                        width: parent.width
                        height: root.row_height

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Math.round(Style.px(8))
                            anchors.rightMargin: Math.round(Style.px(8))
                            spacing: Math.round(Style.px(12))

                            Text {
                                Layout.preferredWidth: Math.round(Style.px(52))
                                text: row.modelData.all_day ? Style.grid_sub_cased("All day") : TimeFormat.format(Timezones.shift(new Date(row.modelData.start_ms)))
                                color: row.live ? Style.pal.today : Style.text_muted
                                font.family: Style.grid_label_font
                                font.pixelSize: Style.fs(-3)
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                text: Style.grid_all_cased(row.modelData.title)
                                color: row.live ? Style.text_fg : Style.text_muted
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-1)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.popup.pick_event(row.index);
                                ThemeAudio.play("cursor");
                            }
                        }
                    }
                }
            }

            Text {
                visible: !root.day_level && root.day_count > root.agenda_rows
                text: Style.grid_sub_cased("+" + (root.day_count - root.agenda_rows) + " more")
                color: Style.text_muted
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(-5)
                font.letterSpacing: Style.grid_sub_tracking / 2
            }

            ReticleSectionLabel {
                visible: root.day_level
                in_grid: true
                label: root.day_count > 0 ? "Event " + (root.popup.event_index + 1) + " of " + root.day_count : CalendarState.is_synced(root.popup.selected) ? "No events" : "Not synced"
            }

            // Laid out on an empty day too, unseen, so the popup's height does not change from day to day.
            ReticleDayDetail {
                id: detail
                visible: root.day_level
                opacity: root.popup.chosen_event !== null ? 1 : 0
                enabled: root.popup.chosen_event !== null
                Layout.fillWidth: true
                popup: root.popup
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
                text: Style.grid_cased(Qt.formatDate(new Date(root.popup.view_year, root.popup.view_month, 1), "MMMM yyyy"))
                color: Style.text_muted
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: Style.grid_tracking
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
                        text: Style.grid_cased(modelData)
                        color: Style.text_muted
                        font.family: Style.grid_label_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: Style.grid_tracking / 2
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

                    DayCell {
                        id: cell
                        required property var modelData

                        popup: root.popup
                        date: cell.modelData
                        in_month: cell.modelData.getMonth() === root.popup.view_month
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 1
                    }
                }
            }
        }

        // Day level: the timeline.
        Loader {
            active: root.day_level
            visible: active
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 11

            sourceComponent: DayTimeline {
                popup: root.popup
            }
        }
    }
}
