pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.grid
import qs.features.audio
import qs.features.popups.frames
import "ReticleCalendar.js" as Pc

// The day level's right column: a one-week strip, the all-day strip, then an hour rail with a block per timed event at
// its time and sized by its length, and a now line. A view over ClockPopup's state (`popup`); the keys stay the
// popup's. Everything that moves with the time reads CalendarState.now_ms, so there is no timer here.
ColumnLayout {
    id: root

    property var popup: null

    readonly property var day: root.popup.selected
    readonly property var events: root.popup.day_events
    readonly property var spans: root.events.map((e, i) => Object.assign({ i: i }, e.all_day ? { whole_day: true } : Pc.day_span(e.start_ms, e.end_ms, root.day)))
    readonly property var whole_day: root.spans.filter(p => p.whole_day)
    readonly property var timed: root.spans.filter(p => !p.whole_day)
    readonly property var hours: Pc.rail_hours(root.timed)
    readonly property bool is_today: root.popup.is_same_day(root.day, new Date(CalendarState.now_ms))
    readonly property real now_hour: Pc.clock_hours(CalendarState.now_ms)
    readonly property bool now_shown: root.is_today && root.now_hour >= root.hours.first && root.now_hour <= root.hours.last
    readonly property real gutter: Math.ceil(gutter_probe.implicitWidth) + Math.round(Style.px(26))
    // Room between the hour labels and the rail, where a cursor beside a block has space to stand.
    readonly property real gutter_gap: Math.round(Style.px(18))
    readonly property var week: root.popup.weeks.find(w => w.days.some(d => root.popup.is_same_day(d, root.day))) || root.popup.weeks[0]
    readonly property color rail_line: Style.hairline_dim.a > 0 ? Style.hairline_dim : Qt.alpha(Style.text_fg, 0.14)

    spacing: Math.round(Style.px(6))

    function time_of(ms) {
        return TimeFormat.format(Timezones.shift(new Date(ms)));
    }

    // The rail is laid out in local hours; its labels read in the zone the popup is cycled to, like the event times.
    function hour_label(h) {
        const d = Timezones.shift(new Date(root.day.getFullYear(), root.day.getMonth(), root.day.getDate(), h));
        return d.getMinutes() === 0 ? TimeFormat.hour_of(d.getHours()) : TimeFormat.format(d);
    }

    // The widest thing the gutter holds: the all-day label or a clock time.
    Text {
        id: gutter_probe
        visible: false
        text: Style.grid_cased("00:00pm")
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-5)
        font.letterSpacing: Style.grid_tracking / 2
    }

    // One line of a block's title, which sets the height of the shortest block.
    Text {
        id: line_probe
        visible: false
        text: "Ag"
        font.family: Style.font_family
        font.pixelSize: Style.fs(-2)
    }

    ReticleSectionLabel {
        in_grid: true
        label: Qt.formatDate(root.day, "dddd MMM d") + " / " + root.events.length + (root.events.length === 1 ? " event" : " events") + (CalendarState.error !== "" ? " / sync error" : "")
    }

    RowLayout {
        id: strip
        Layout.fillWidth: true
        spacing: Math.round(Style.px(4))

        Repeater {
            model: root.week.days

            DayCell {
                required property var modelData
                popup: root.popup
                date: modelData
                in_strip: true
                fit_width: Math.floor((strip.width - 6 * strip.spacing) / 7)
                Layout.fillWidth: true
                Layout.preferredWidth: 1
            }
        }
    }

    RowLayout {
        visible: root.whole_day.length > 0
        Layout.fillWidth: true
        Layout.topMargin: Math.round(Style.px(2))
        spacing: 0

        Text {
            Layout.preferredWidth: root.gutter
            text: Style.grid_cased("All day")
            color: Style.text_muted
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: Style.grid_tracking / 2
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(Style.px(4))

            Repeater {
                model: root.whole_day

                EventBlock {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: Math.max(Math.round(Style.px(22)), Math.ceil(line_probe.implicitHeight) + 4)
                    event_number: modelData.i
                    all_day: true
                }
            }
        }
    }

    Item {
        id: rail
        Layout.fillWidth: true
        Layout.fillHeight: true

        readonly property real pad: Math.round(Style.px(8))
        readonly property real hour_px: Math.max(1, (rail.height - 2 * rail.pad) / (root.hours.last - root.hours.first))
        readonly property real min_block: Math.max(Math.round(Style.px(18)), Math.ceil(line_probe.implicitHeight))
        readonly property var placed: Pc.place(root.timed, root.hours, (rail.min_block + 2) / rail.hour_px, (rail.min_block + 6) / rail.hour_px, Math.round(rail.min_block * 0.75) / rail.hour_px)
        // A long day on a short rail labels every second hour or so.
        readonly property int label_step: Math.max(1, Math.ceil((gutter_probe.implicitHeight + 2) / rail.hour_px))
        readonly property real lane_width: rail.width - root.gutter
        readonly property real now_y: rail.y_of(root.now_hour)

        function y_of(hour) {
            return rail.pad + (hour - root.hours.first) * rail.hour_px;
        }

        Repeater {
            model: root.hours.last - root.hours.first + 1

            Item {
                id: mark
                required property int index
                y: Math.round(rail.y_of(root.hours.first + mark.index))
                width: rail.width

                Text {
                    // The now label takes the gutter where the two would touch.
                    visible: mark.index % rail.label_step === 0 && (!root.now_shown || Math.abs(rail.now_y - mark.y) > implicitHeight)
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.gutter - root.gutter_gap
                    horizontalAlignment: Text.AlignRight
                    text: Style.grid_cased(root.hour_label(root.hours.first + mark.index))
                    color: Style.text_muted
                    font.family: Style.grid_label_font
                    font.pixelSize: Style.fs(-5)
                }

                Rectangle {
                    x: root.gutter - Math.round(Style.px(4))
                    width: rail.width - x
                    height: 1
                    color: root.rail_line
                }
            }
        }

        Text {
            visible: root.events.length === 0
            x: root.gutter + Math.round(Style.px(8))
            y: rail.pad + Math.round(Style.px(8))
            text: Style.grid_sub_cased(CalendarState.is_synced(root.day) ? "No events" : "Not synced")
            color: Style.text_dim
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-3)
        }

        Repeater {
            model: rail.placed

            EventBlock {
                required property var modelData
                readonly property real slot: rail.lane_width / modelData.lanes
                x: Math.round(root.gutter + modelData.lane * slot)
                y: Math.round(rail.y_of(modelData.s)) + 1
                width: modelData.wide ? rail.lane_width : Math.round(slot * modelData.span) - (modelData.lane + modelData.span < modelData.lanes ? Math.round(Style.px(4)) : 0)
                height: Math.round((modelData.en - modelData.s) * rail.hour_px) - 2
                clear_height: modelData.wide ? Math.round(modelData.clear * rail.hour_px) - 2 : height
                z: modelData.lane
                overlaid: modelData.lane > 0
                event_number: modelData.i
                day_fraction: (modelData.s - root.hours.first) / (root.hours.last - root.hours.first)
            }
        }

        // Now: a line across the rail, the time in the gutter and the wait for the next event at the right.
        Item {
            visible: root.now_shown
            y: Math.round(rail.now_y)
            width: rail.width
            z: 100

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: root.gutter - root.gutter_gap
                horizontalAlignment: Text.AlignRight
                text: Style.grid_cased(root.time_of(CalendarState.now_ms))
                color: Style.pal.today
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(-5)
            }

            GridTile {
                x: root.gutter - width
                y: -Math.round(height / 2)
                width: 7
                height: 7
                kind: "block"
                now_mark: true
            }

            Rectangle {
                x: root.gutter
                y: -1
                width: rail.lane_width
                height: 2
                color: Style.pal.today
            }

            Rectangle {
                visible: root.popup.card_event !== null
                anchors.right: parent.right
                y: -height - 1
                width: wait_label.implicitWidth + Math.round(Style.px(10))
                height: wait_label.implicitHeight + 2
                color: Style.pal.today

                Text {
                    id: wait_label
                    anchors.centerIn: parent
                    text: Style.grid_cased(!root.popup.card_event ? "" : root.popup.card_live ? "Ends " + root.time_of(root.popup.card_event.end_ms) : "Next in " + Pc.wait_text(root.popup.card_minutes))
                    color: Style.frame_color.a > 0 ? Qt.darker(Style.frame_color, 1.6) : Theme.bg_crust
                    font.family: Style.grid_label_font
                    font.pixelSize: Style.fs(-5)
                    font.weight: Font.Bold
                }
            }
        }
    }

    // One event on the rail or in the all-day strip: the style's block with the time and title over it.
    component EventBlock: Item {
        id: block

        property int event_number: -1
        property bool all_day: false
        property real day_fraction: 0
        // Drawn on top of a wider block.
        property bool overlaid: false
        // The height no later block covers; the text stays inside it.
        property real clear_height: block.height

        readonly property var event: root.events[block.event_number] || null
        readonly property bool chosen: block.event_number === root.popup.event_index
        readonly property bool live: block.event !== null && CalendarState.is_live(block.event)
        readonly property bool past: block.event !== null && !block.event.all_day && block.event.end_ms <= CalendarState.now_ms
        readonly property bool inverted: block.chosen && Style.selection_inverse
        readonly property bool roomy: !block.all_day && block.clear_height >= 2 * line_probe.implicitHeight + Math.round(Style.px(8))
        readonly property color ink: block.inverted ? Style.selection_fg : Style.text_fg
        readonly property color sub_ink: block.inverted ? Style.selection_fg : block.live ? Style.pal.today : Qt.alpha(Style.text_fg, 0.66)
        readonly property real left_room: tile.art_room + tile.cursor_room
        readonly property real right_room: Math.max(Math.round(Style.px(6)), tile.trail_room)

        // Solid ground, so neither the hour lines nor a wider block under this one show through a tint.
        Rectangle {
            anchors.fill: parent
            anchors.margins: block.overlaid ? -2 : 0
            color: Style.frame_color.a > 0 ? Qt.alpha(Style.frame_color, 1) : Theme.bg_crust
        }

        Item {
            anchors.fill: parent
            opacity: block.past && !block.chosen ? 0.5 : 1

            GridTile {
                id: tile
                anchors.fill: parent
                kind: "block"
                picked: block.chosen
                index: block.event_number
                day_fraction: block.day_fraction
                quarters: block.all_day || !block.event ? 0 : Math.max(1, Math.round((block.event.end_ms - block.event.start_ms) / 900000))
                line_band: block.roomy ? Math.round(line_probe.implicitHeight) + Math.round(Style.px(6)) : block.clear_height
            }

            // Short blocks: the time and the title on one line.
            RowLayout {
                visible: !block.roomy
                x: block.left_room
                width: block.width - block.left_room - block.right_room
                height: block.clear_height
                spacing: Math.round(Style.px(8))

                Text {
                    // A narrow lane keeps its room for the title; the rail gives the time.
                    visible: !block.all_day && block.width >= Math.round(Style.px(150))
                    text: block.event ? root.time_of(block.event.start_ms) : ""
                    color: block.sub_ink
                    font.family: Style.grid_label_font
                    font.pixelSize: Style.fs(-4)
                }

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: Style.grid_all_cased(block.event ? block.event.title : "")
                    color: block.ink
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-2)
                }
            }

            // Tall blocks: the title wraps, the times and place sit under it.
            Column {
                visible: block.roomy
                x: block.left_room
                y: Math.round(Style.px(3))
                width: block.width - block.left_room - block.right_room
                spacing: Math.round(Style.px(2))

                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: Math.max(1, Math.floor((block.clear_height - Math.round(Style.px(6)) - times.implicitHeight) / line_probe.implicitHeight))
                    elide: Text.ElideRight
                    text: Style.grid_all_cased(block.event ? block.event.title : "")
                    color: block.ink
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-2)
                }

                Text {
                    id: times
                    width: parent.width
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: !block.event ? "" : root.time_of(block.event.start_ms) + " - " + root.time_of(block.event.end_ms) + (block.event.location !== "" && block.width > Math.round(Style.px(260)) ? " / " + block.event.location : "")
                    color: block.sub_ink
                    font.family: Style.grid_label_font
                    font.pixelSize: Style.fs(-4)
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.popup.pick_event(block.event_number);
                ThemeAudio.play("cursor");
            }
        }
    }
}
