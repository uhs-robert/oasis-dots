pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import "PeakCalendar.js" as Pc

// The day as an hour timeline: a six-hour span with a rule and label per hour, an outlined block per timed event (side
// by side where they overlap), the chosen block lit and a NOW line on today. All-day events sit in a strip above. A view
// over ClockPopup's state (`popup`); a click on a block calls its pick_event. The height is the caller's, so the same
// view fills a short slot at month level and a tall one at day level.
Item {
    id: root

    property var popup: null
    readonly property var events: root.popup ? root.popup.day_events : []
    readonly property int hours: 6
    readonly property real label_width: Math.round(Style.px(40))
    readonly property real gutter: Math.round(Style.px(8))
    readonly property real strip_height: Math.round(Style.px(20))
    readonly property int strip_rows: Math.min(2, root.all_day.length)
    readonly property var all_day: root.events.map((e, i) => ({ event: e, index: i })).filter(item => item.event.all_day)
    // Blocks keep the events' index into the popup's list, which the chosen row is counted in.
    readonly property var timed: root.events.map((e, i) => ({ event: e, index: i })).filter(item => !item.event.all_day).map(item => ({
        event: item.event,
        index: item.index,
        start: Pc.hours_of(Timezones.shift(new Date(item.event.start_ms))),
        end: Pc.hours_of(Timezones.shift(new Date(item.event.end_ms))) + (item.event.end_ms - item.event.start_ms >= 86400000 ? 24 : 0)
    }))
    readonly property var lane_of: Pc.lanes(root.timed.map(item => ({ start: item.start, end: item.end })))
    readonly property bool is_today: root.popup ? root.popup.is_same_day(root.popup.selected, root.popup.today) : false
    readonly property real now_hour: root.is_today ? Pc.hours_of(Timezones.shift(new Date(CalendarState.now_ms))) : -1
    readonly property var chosen_block: root.popup && root.popup.day_level ? root.timed.find(item => item.index === root.popup.event_index) || null : null
    readonly property int first_hour: Pc.span_start(root.timed.length > 0 ? root.timed[0].start : -1, root.now_hour, root.hours, root.chosen_block ? root.chosen_block.start : -1, root.chosen_block ? root.chosen_block.end : -1)
    // Timed events wholly outside the span, so a day with a late meeting still says there is one.
    readonly property int hidden_count: root.timed.filter(item => Pc.block_rect(item.start, item.end, root.first_hour, root.hours, 100, 0) === null).length

    readonly property real plot_top: root.strip_rows > 0 ? root.strip_rows * root.strip_height + root.gutter : 0
    readonly property real plot_height: Math.max(1, root.height - root.plot_top - (root.hidden_count > 0 ? Math.round(Style.px(16)) : 0))
    readonly property real block_x: root.label_width + root.gutter
    readonly property real block_width: Math.max(1, root.width - root.block_x - 1)

    implicitHeight: Math.round(Style.px(160))

    Text {
        anchors.centerIn: parent
        visible: root.events.length === 0
        text: !root.popup.agenda_on ? "CALENDAR NOT SET UP" : CalendarState.is_synced(root.popup.selected) ? "NO EVENTS" : "NOT SYNCED"
        color: Style.text_dim
        font.family: Style.number_font
        font.pixelSize: Style.fs(-3)
        font.letterSpacing: 2
    }

    Column {
        visible: root.strip_rows > 0
        width: root.width
        spacing: 0

        Repeater {
            model: root.all_day.slice(0, 2)

            Rectangle {
                id: bar
                required property var modelData
                readonly property bool chosen: root.popup.day_level && bar.modelData.index === root.popup.event_index
                readonly property bool inverted: bar.chosen && Style.selection_inverse

                x: root.block_x
                width: root.block_width
                height: root.strip_height - 2
                color: bar.chosen ? Style.selection_bg : Qt.alpha(Style.text_fg, 0.08)
                border.width: 1
                border.color: bar.chosen ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Math.round(Style.px(8))
                    anchors.rightMargin: Math.round(Style.px(8))
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: bar.modelData.event.title
                    color: bar.inverted ? Style.selection_fg : Style.text_fg
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-3)
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.popup.pick_event(bar.modelData.index)
                }
            }
        }
    }

    Item {
        id: plot
        visible: root.events.length > 0
        y: root.plot_top
        width: root.width
        height: root.plot_height
        clip: true

        Rectangle {
            x: root.label_width
            width: 1
            height: parent.height
            color: Qt.alpha(Style.text_fg, 0.22)
        }

        Repeater {
            model: root.hours

            Item {
                id: hour
                required property int index
                y: Math.round(hour.index * root.plot_height / root.hours)
                width: plot.width
                height: 1

                Text {
                    y: hour.index === 0 ? 0 : -Math.round(height / 2)
                    text: Pc.hour_label(root.first_hour + hour.index)
                    color: Style.text_muted
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-5)
                }

                Rectangle {
                    x: root.block_x
                    width: root.block_width
                    height: 1
                    color: Qt.alpha(Style.text_fg, 0.12)
                }
            }
        }

        Repeater {
            model: root.timed

            Rectangle {
                id: block
                required property var modelData
                required property int index

                readonly property var rect: Pc.block_rect(block.modelData.start, block.modelData.end, root.first_hour, root.hours, root.plot_height, Math.round(Style.px(18)))
                readonly property var lane: root.lane_of[block.index] || { lane: 0, lanes: 1 }
                readonly property bool chosen: root.popup.day_level && block.modelData.index === root.popup.event_index
                readonly property bool live: CalendarState.is_live(block.modelData.event)
                readonly property bool inverted: block.chosen && Style.selection_inverse

                visible: block.rect !== null
                x: root.block_x + block.lane.lane * root.block_width / block.lane.lanes
                y: block.rect ? block.rect.y : 0
                width: root.block_width / block.lane.lanes - (block.lane.lanes > 1 ? 2 : 0)
                height: block.rect ? block.rect.h : 0
                // Opaque base, so the hour rules do not show through the tint.
                color: Style.frame_color
                border.width: 1
                border.color: block.chosen || block.live ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)
                clip: true

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    color: block.chosen ? Qt.alpha(Style.text_accent, 0.32) : block.live ? Qt.alpha(Style.text_accent, 0.18) : Qt.alpha(Style.text_fg, 0.08)
                }

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Math.round(Style.px(6))
                    anchors.topMargin: Math.round(Style.px(2))

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        text: block.modelData.event.title
                        color: block.inverted ? Style.selection_fg : Style.text_fg
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-3)
                    }

                    Text {
                        visible: block.height >= Math.round(Style.px(36))
                        width: parent.width
                        elide: Text.ElideRight
                        text: TimeFormat.format(Timezones.shift(new Date(block.modelData.event.start_ms))) + " - " + TimeFormat.format(Timezones.shift(new Date(block.modelData.event.end_ms)))
                        color: block.inverted ? Style.selection_fg : Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-5)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.popup.pick_event(block.modelData.index)
                }
            }
        }

        // The NOW line crosses the whole span, with its tag at the right end above the line.
        Item {
            readonly property real line_y: Pc.now_y(root.now_hour, root.first_hour, root.hours, root.plot_height)
            visible: line_y >= 0
            y: line_y
            width: plot.width
            height: 1
            z: 2

            Rectangle {
                x: root.label_width
                width: root.width - root.label_width
                height: 1
                color: Style.text_accent
            }

            Text {
                anchors.right: parent.right
                anchors.bottom: parent.top
                text: "NOW"
                color: Style.text_accent
                font.family: Style.number_font
                font.pixelSize: Style.fs(-5)
                font.letterSpacing: 1
            }
        }
    }

    Text {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root.hidden_count > 0
        text: "+" + root.hidden_count + " OUTSIDE " + Pc.hour_label(root.first_hour) + " - " + Pc.hour_label(root.first_hour + root.hours)
        color: Style.text_dim
        font.family: Style.number_font
        font.pixelSize: Style.fs(-5)
        font.letterSpacing: 1
    }
}
