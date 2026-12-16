import QtQuick
import QtQuick.Layouts
import qs.core
import qs.theme
import qs.features.audio

// The head of the Reticle calendar: the time row, the countdown card and the zone chips. A view over
// ClockPopup's state (`popup`), which keeps the clock, the countdown words and the zone choice. A style's grid_clock_art
// draws the time in place of the digits, given this head as `head` (popup.title_now is the time, `digits` the text).
// An art that sets `takes_date: true` draws `date_text` itself, and the head leaves its own date out.
ColumnLayout {
    id: root

    property var popup: null
    readonly property string digits: TimeFormat.digits(root.popup.title_now, PowerSource.on_ac)
    readonly property string date_text: Style.grid_sub_cased(Qt.formatDate(root.popup.title_now, "ddd MMM dd") + " / " + (Timezones.abbrevs[Timezones.index] || ""))

    spacing: Math.round(Style.px(10))

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(12))

        Text {
            visible: Style.grid_clock_art === ""
            text: root.digits
            color: Style.text_fg
            font.family: Style.number_font
            font.pixelSize: Style.fs(14)
        }

        Loader {
            id: date_loader
            active: Style.grid_clock_art !== ""
            visible: active
            source: StyleArt.widget_url(Style.grid_clock_art)
            onLoaded: item.head = root
        }

        Text {
            visible: !date_loader.item || !date_loader.item.takes_date
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignBottom
            Layout.bottomMargin: Math.round(Style.px(4))
            text: root.date_text
            elide: Text.ElideRight
            color: Style.text_muted
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-3)
            font.letterSpacing: Style.grid_sub_tracking
        }
    }

    CountdownCard {
        id: countdown
        Layout.fillWidth: true
        time_text: root.popup.card_event ? root.popup.clock_text(root.popup.card_event.start_ms) : ""
        title_text: root.popup.card_event ? root.popup.card_event.title : Style.grid_sub_cased(root.popup.agenda_on ? "No meeting today" : "No calendar")
        tag_text: root.popup.card_live ? "Now" : root.popup.card_event ? "In" : ""
        value_text: root.popup.card_live ? "Ends " + root.popup.clock_text(root.popup.card_event.end_ms) : root.popup.card_event ? countdown.minutes_text(root.popup.card_minutes) : ""
        progress: root.popup.card_progress
        mark_last: root.popup.card_live || (root.popup.card_counting && root.popup.card_progress > 0.9)
        dim: !root.popup.card_live && !root.popup.card_counting
        foot_text: root.popup.card_live ? "Started " + root.popup.clock_text(root.popup.card_event.start_ms) : root.popup.card_counting ? "" : !root.popup.card_event ? (root.popup.agenda_on ? "No countdown" : "Calendar not set up") : "Counts down from " + root.popup.clock_text(root.popup.card_event.start_ms - CalendarState.chip_window_minutes * 60000)
    }

    Row {
        spacing: Math.round(Style.px(8))

        Repeater {
            model: Timezones.zones

            Text {
                id: chip
                required property int index

                readonly property bool active: index === Timezones.index

                text: Style.grid_cased(Timezones.abbrevs[index] || "...")
                color: active ? Style.chip_active_fg : Style.chip_fg.a > 0 ? Style.chip_fg : Style.pal.secondary
                leftPadding: Math.round(Style.px(10))
                rightPadding: Math.round(Style.px(10))
                topPadding: Math.round(Style.px(5))
                bottomPadding: Math.round(Style.px(5))
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: Style.grid_tracking / 2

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
