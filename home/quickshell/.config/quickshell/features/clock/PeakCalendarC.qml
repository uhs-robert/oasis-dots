pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.audio
import qs.features.popups.frames
import qs.styles.peak.widgets as Peak
import "PeakCalendar.js" as Pc

// TEMP(calendar-compare): calendar C, the narrow layout. The month is a progress gauge and a seven-day strip, the
// day is an hour timeline with a NOW line. Month level shows the clock head over the strip and a short timeline; day
// level drops the head and gives the room to a tall timeline, the detail box and the action buttons. The body keeps one
// height across both. A view over ClockPopup's state (`popup`); the title strip is the frame's, and there are no ticks.
Item {
    id: root

    property var popup: null
    readonly property bool day_level: root.popup.day_level
    readonly property var progress: Pc.month_progress(root.popup.selected)
    readonly property var week: Pc.week_of(root.popup.selected, root.popup.week_start)

    implicitHeight: Math.round(Style.px(560))

    ColumnLayout {
        anchors.fill: parent
        spacing: Math.round(Style.px(10))

        PeakClockHead {
            visible: !root.day_level
            Layout.fillWidth: true
            popup: root.popup
        }

        RowLayout {
            visible: !root.day_level
            Layout.fillWidth: true
            spacing: Math.round(Style.px(10))

            Text {
                text: Qt.formatDate(root.popup.selected, "MMM yyyy").toUpperCase()
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: 2
            }

            Peak.Gauge {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(Style.px(8))
                mode: "blocks"
                blocks: root.progress.days
                value: root.progress.fraction
            }

            Text {
                text: "DAY " + root.progress.day + " OF " + root.progress.days
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: 2
            }
        }

        RowLayout {
            visible: !root.day_level
            Layout.fillWidth: true
            spacing: Math.round(Style.px(6))

            Repeater {
                model: root.week

                Item {
                    id: cell
                    required property var modelData

                    readonly property bool chosen: root.popup.is_same_day(cell.modelData, root.popup.selected)
                    readonly property bool is_today: root.popup.is_same_day(cell.modelData, root.popup.today)
                    readonly property bool inverted: cell.chosen && Style.selection_inverse
                    readonly property var events: CalendarState.events_on(cell.modelData)

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: Math.round(Style.px(66))

                    Rectangle {
                        anchors.fill: parent
                        color: cell.chosen ? Style.selection_bg : "transparent"
                        border.width: 1
                        border.color: cell.chosen ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: Math.round(Style.px(3))

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDate(cell.modelData, "ddd").slice(0, 2).toUpperCase()
                            color: cell.inverted ? Style.selection_fg : Style.text_muted
                            font.family: Style.number_font
                            font.pixelSize: Style.fs(-5)
                            font.letterSpacing: 1
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: cell.modelData.getDate()
                            color: cell.inverted ? Style.selection_fg : cell.is_today ? Style.pal.today : Style.text_fg
                            font.family: Style.number_font
                            font.pixelSize: Style.fs(3)
                        }

                        // One small block per event, up to three.
                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 1

                            Repeater {
                                model: Math.min(3, cell.events.length)

                                Rectangle {
                                    width: Math.round(Style.px(10))
                                    height: Math.round(Style.px(3))
                                    color: cell.inverted ? Style.selection_fg : Style.text_accent
                                }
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

        PeakSectionLabel {
            label: Qt.formatDate(root.popup.selected, "ddd MMM d") + (root.day_level ? " / " + root.popup.day_events.length + (root.popup.day_events.length === 1 ? " event" : " events") : "") + (CalendarState.error !== "" ? " / sync error" : "")
        }

        PeakTimeline {
            Layout.fillWidth: true
            Layout.fillHeight: true
            popup: root.popup
        }

        PeakDayDetail {
            visible: root.day_level && root.popup.chosen_event !== null
            Layout.fillWidth: true
            popup: root.popup
        }
    }
}
