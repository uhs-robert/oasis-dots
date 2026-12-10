import QtQuick
import QtQuick.Layouts
import qs.core
import qs.theme
import qs.features.audio

// The head both Peak calendar layouts share: the time row, the countdown card and the zone chips. A view over
// ClockPopup's state (`popup`), which keeps the clock, the countdown words and the zone choice.
ColumnLayout {
    id: root

    property var popup: null

    spacing: Math.round(Style.px(10))

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(12))

        Text {
            text: TimeFormat.digits(root.popup.title_now, PowerSource.on_ac)
            color: Style.text_fg
            font.family: Style.number_font
            font.pixelSize: Style.fs(14)
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignBottom
            Layout.bottomMargin: Math.round(Style.px(4))
            text: Qt.formatDate(root.popup.title_now, "ddd MMM dd").toUpperCase() + " / " + (Timezones.abbrevs[Timezones.index] || "")
            elide: Text.ElideRight
            color: Style.text_muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-3)
            font.letterSpacing: 2
        }
    }

    CountdownCard {
        id: countdown
        Layout.fillWidth: true
        time_text: root.popup.card_event ? root.popup.clock_text(root.popup.card_event.start_ms) : ""
        title_text: root.popup.card_event ? root.popup.card_event.title : root.popup.agenda_on ? "NO MEETING TODAY" : "NO CALENDAR"
        tag_text: root.popup.card_live ? "NOW" : root.popup.card_event ? "IN" : ""
        value_text: root.popup.card_live ? "ENDS " + root.popup.clock_text(root.popup.card_event.end_ms) : root.popup.card_event ? countdown.minutes_text(root.popup.card_minutes) : ""
        progress: root.popup.card_progress
        mark_last: root.popup.card_live || (root.popup.card_counting && root.popup.card_progress > 0.9)
        dim: !root.popup.card_live && !root.popup.card_counting
        foot_text: root.popup.card_live ? "STARTED " + root.popup.clock_text(root.popup.card_event.start_ms) : root.popup.card_counting ? "" : !root.popup.card_event ? (root.popup.agenda_on ? "NO COUNTDOWN" : "CALENDAR NOT SET UP") : "COUNTS DOWN FROM " + root.popup.clock_text(root.popup.card_event.start_ms - CalendarState.chip_window_minutes * 60000)
    }

    Row {
        spacing: Math.round(Style.px(8))

        Repeater {
            model: Timezones.zones

            Text {
                id: chip
                required property int index

                readonly property bool active: index === Timezones.index

                text: (Timezones.abbrevs[index] || "...").toUpperCase()
                color: active ? Style.chip_active_fg : Style.chip_fg
                leftPadding: Math.round(Style.px(10))
                rightPadding: Math.round(Style.px(10))
                topPadding: Math.round(Style.px(5))
                bottomPadding: Math.round(Style.px(5))
                font.family: Style.number_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1

                Rectangle {
                    z: -1
                    anchors.fill: parent
                    color: chip.active ? Style.chip_active_bg : "transparent"
                    border.width: 1
                    border.color: chip.active ? Style.chip_active_border : Style.chip_border
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        Timezones.index = chip.index;
                        ThemeAudio.play("cursor");
                    }
                }
            }
        }
    }
}
