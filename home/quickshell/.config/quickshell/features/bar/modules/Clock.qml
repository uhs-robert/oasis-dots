import QtQuick
import Quickshell
import qs.core
import qs.theme
import qs.ui.effects
import qs.features.clock.markers as Marker
import qs.styles.modern.widgets as Modern
import qs.features.clock
import qs.features.weather
import qs.features.popups
import "../VerticalLayout.js" as VerticalLayout

Row {
    id: root

    property bool compact: false
    // On a left or right bar the clock is a stack (ClockStack): hours over minutes, no seconds, zone or date.
    property bool vertical: false
    property string screen_name: ""
    property int bar_height: 30
    // The width the stack may use: the bar's thickness less the island's capsule inset, its border and the air (as BarModule.cross).
    readonly property real cross: VerticalLayout.cross_width(root.bar_height, Style.bar_capsule + Style.bar_border_width * 2 + VerticalLayout.air_px)
    property Item island: null
    property color island_color: "transparent"
    // Set by a lualine section with a strong fill (lualine_z); the clock then opens its own popup.
    property bool on_accent: false
    readonly property color ink: Theme.bg_crust
    // Set by the bar when its oasis horizon art sits behind this clock; it needs room for the palm and sky.
    property bool horizon: false
    readonly property date date: clock.date
    spacing: 6
    leftPadding: root.horizon ? 24 : 0
    // The right room balances the palm around the time; a meeting marker already fills that side.
    rightPadding: root.horizon ? (meeting_marker.visible ? 8 : 22) : 0
    transform: Translate { y: root.horizon ? -4 : 0 }

    // The clock is not a BarModule, so it carries the three members HoverPopup reads from one. Its hover zone is the
    // clock entry only; the island's padding and its neighbours are outside it, which the helper's close grace bridges.
    readonly property string module_name: "clock"
    property bool cell_hovered: false
    readonly property bool hovered: hover.hovered || root.cell_hovered
    // The popup replaces the agenda tooltip where hover opens it.
    readonly property bool hover_active: !!root.island

    // The click entry for the clock's own tap, a lualine cell and the island background: through the helper, so a click pins.
    function click_popup() {
        if (!root.island) return;
        if (root.hover_active) hover_popup.click();
        else Popups.toggle("clock", root.island, root.island_color, root.screen_name);
    }

    HoverPopup {
        id: hover_popup
        popup_name: "clock"
        module: root
        enabled: root.hover_active
    }

    TapHandler {
        enabled: root.on_accent && !!root.island
        onTapped: root.click_popup()
    }

    // Just before a meeting the bar shows the minutes left; under way, a live mark in the style's own form. The title is on hover.
    readonly property bool chip_shown: CalendarState.chip_event !== null
    // What the marker draws, shared by the top-bar marker here and the side-bar one in ClockStack.
    readonly property bool meeting_shown: CalendarState.in_meeting || root.chip_shown
    readonly property int meeting_minutes: root.chip_shown ? CalendarState.minutes_to(CalendarState.chip_event) : 0
    readonly property real meeting_progress: root.chip_shown ? Math.max(0, Math.min(1, 1 - root.meeting_minutes / CalendarState.chip_window_minutes)) : 1
    readonly property string agenda_tip: {
        // Times follow the zone the clock shows, as its digits do.
        const span = e => TimeFormat.format(Timezones.shift(new Date(e.start_ms))) + " - " + TimeFormat.format(Timezones.shift(new Date(e.end_ms)));
        const now = CalendarState.in_meeting ? "Now: " + CalendarState.current_event.title + "\n" + span(CalendarState.current_event) : "";
        // While a meeting is live only a meeting inside the countdown window counts as next.
        const next = CalendarState.in_meeting ? CalendarState.chip_event : CalendarState.chip_event || CalendarState.next_event_today;
        const later = next ? "Next: " + next.title + "\n" + span(next) + " (in " + CalendarState.minutes_to(next) + " min)" : "";
        return now !== "" && later !== "" ? now + "\n" + later : now + later;
    }
    // A side bar drops the date from the clock, so the tooltip leads with it.
    readonly property string tip_text: !root.vertical ? root.agenda_tip : Qt.formatDateTime(root.shifted, "dddd, MMMM d") + (TimeFormat.h24 ? "" : " (" + TimeFormat.meridiem(root.shifted) + ")") + (root.agenda_tip !== "" ? "\n" + root.agenda_tip : "")
    onTip_textChanged: {
        if (!hover.hovered || root.hover_active) return;
        if (root.tip_text !== "") Tooltip.show(root, root.tip_text, "calendar", true);
        else Tooltip.hide(root);
    }

    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (hovered && root.tip_text !== "" && !root.hover_active) Tooltip.show(root, root.tip_text, "calendar", true);
            else Tooltip.hide(root);
        }
    }

    SystemClock {
        id: clock
        precision: root.show_seconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    // Seconds tick once a second, so they are dropped on battery.
    readonly property bool show_seconds: !root.compact && PowerSource.on_ac
    readonly property var shifted: Timezones.shift(clock.date)

    // Styles with a clock chip draw the digits on it and the zone beside it.
    readonly property bool chip: Style.bar_clock_bg.a > 0
    readonly property bool capsule: Style.bar_clock_layout === "capsule"
    // Lualine: bold digits, the zone and date dimmed after them.
    readonly property bool lualine: Style.bar_lualine
    readonly property string digits_text: TimeFormat.digits(root.shifted, root.show_seconds)
    readonly property string zone_text: root.compact ? "" : Timezones.is_local ? Qt.formatDateTime(root.shifted, "t") : Timezones.abbrev
    readonly property string time_text: root.zone_text === "" ? root.digits_text : root.digits_text + " " + root.zone_text

    readonly property string date_text: Qt.formatDateTime(root.shifted, "ddd MMM dd")

    // nes: a Dragon Quest window holding a pixel sun or moon, the time, and the date in the secondary colour.
    readonly property bool dq: Style.console_views === "nes" && !root.capsule

    readonly property var sprite_colors: [Theme.theme_secondary_strong, Theme.theme_secondary]
    readonly property var sprite_rows: root.daytime ? [".....11.....", ".1...11...1.", "..1......1..", "....0000....", "...011110...", "11.011110.11", "11.011110.11", "...011110...", "....0000....", "..1......1..", ".1...11...1.", ".....11....."] : ["....0000....", "..00111100..", ".0111110000.", ".0111100....", "011110......", "011110......", "011110......", "011110......", ".0111100....", ".0111110000.", "..00111100..", "....0000...."]

    function minute_of(hhmm) {
        const m = /^(\d{1,2}):(\d{2})/.exec(hhmm || "");
        return m ? Number(m[1]) * 60 + Number(m[2]) : -1;
    }

    // Sunrise and sunset are in the weather location's clock, so its minute is taken there; without weather, day is 06:00 to 18:00 in the shown zone.
    readonly property bool daytime: {
        if (!root.dq) return true;
        const rise = root.minute_of(WeatherState.sunrise);
        const set = root.minute_of(WeatherState.sunset);
        if (WeatherState.has_data && rise >= 0 && set > rise) {
            const there = new Date(clock.date.getTime() + WeatherState.utc_offset * 1000);
            const now = there.getUTCHours() * 60 + there.getUTCMinutes();
            return now >= rise && now < set;
        }
        const now = root.shifted.getHours() * 60 + root.shifted.getMinutes();
        return now >= 360 && now < 1080;
    }

    // Proportional fonts would resize the island every tick; tabular digits and a width floor hold it still.
    TextMetrics {
        id: time_metrics
        text: (root.capsule ? root.digits_text : time_label.text).replace(/\d/g, "0")
        font: root.capsule && capsule_loader.item ? capsule_loader.item.time_font : time_label.font
    }

    Loader {
        id: capsule_loader
        active: root.capsule && !root.vertical
        visible: active
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: Modern.CapsuleClock {
            time_text: root.digits_text
            zone_text: root.zone_text
            date_text: root.date_text
            compact: root.compact
            time_floor: time_metrics.advanceWidth
        }
    }

    Text {
        visible: Style.bar_clock_brackets.a > 0 && !root.capsule && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        text: "["
        color: Style.bar_clock_brackets
        font: time_label.font
    }

    Text {
        visible: root.lualine && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{f0954}"
        color: root.on_accent ? root.ink : Theme.theme_primary
        font.family: Style.bar_font_family
        font.pixelSize: Style.bar_clock_size || Style.bar_glyph_size
    }

    PixelSprite {
        visible: root.dq && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        pixel: 1
        colors: root.sprite_colors
        rows: root.sprite_rows
    }

    ClockStack {
        visible: root.vertical
        shifted: root.shifted
        cross: root.cross
        chip: root.chip
        capsule: root.capsule
        lualine: root.lualine
        on_accent: root.on_accent
        ink: root.ink
        sprite_shown: root.dq
        sprite_rows: root.sprite_rows
        sprite_colors: root.sprite_colors
        marker_font: marker_font.font
        meeting_shown: root.meeting_shown
        meeting_minutes: root.meeting_minutes
        meeting_progress: root.meeting_progress
    }

    Rectangle {
        visible: !root.capsule && !root.vertical
        readonly property real pad: root.chip ? 5 : 0
        anchors.verticalCenter: parent.verticalCenter
        width: time_label.width + pad * 2
        height: time_label.height + pad
        radius: 3
        color: root.chip ? Style.bar_clock_bg : "transparent"

        // The whole clock row boxed (bar_clock_border). A child of the first row item, not of the row, so the
        // row's layout does not take it for an item; x and width are measured from the row's left edge.
        Rectangle {
            visible: Style.bar_clock_border.a > 0
            x: -parent.x - box_pad
            y: Math.round((parent.height - height) / 2)
            width: root.width + box_pad * 2
            // Text height plus room for the outline, kept under the bar.
            height: Math.round(Math.min(root.bar_height, Style.bar_font_size * 2.2))
            readonly property int box_pad: 10
            color: "transparent"
            border.width: 1
            border.color: Style.bar_clock_border
        }

        Text {
            id: time_label
            x: parent.pad
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(implicitWidth, Math.ceil(time_metrics.advanceWidth))
            text: root.on_accent ? (TimeFormat.h24 ? root.digits_text : root.digits_text + " " + TimeFormat.meridiem(root.shifted)) : root.chip || root.lualine ? root.digits_text : root.time_text
            color: root.on_accent ? root.ink : root.chip || root.lualine ? Style.bar_clock_fg : Style.bar_fg
            font.family: root.chip ? Style.bar_clock_font : Style.bar_font_family
            font.features: { "tnum": 1 }
            font.weight: root.horizon ? Font.DemiBold : Font.Normal
            style: root.chip ? Text.Normal : Style.bar_text_style
            styleColor: Style.bar_glow_color
            font.pixelSize: root.lualine ? Style.bar_clock_size || Style.bar_glyph_size : root.chip ? Style.bar_font_size + 2 : Style.bar_font_size
            font.capitalization: Style.bar_capitalization
            font.letterSpacing: root.chip ? 0 : Style.bar_letter_spacing
        }
    }

    Text {
        visible: (root.chip || root.lualine) && root.zone_text !== "" && !root.capsule && !root.on_accent && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        text: root.zone_text
        color: root.lualine ? Style.text_dim : Style.bar_fg
        font.family: Style.bar_font_family
        style: Style.bar_text_style
        styleColor: Style.bar_glow_color
        font.pixelSize: Style.bar_font_size
        font.capitalization: Style.bar_capitalization
        font.letterSpacing: Style.bar_letter_spacing
    }

    // The style's divider between bar items: the watch tick, or a glyph (nes has none).
    component Divider: Item {
        id: sep
        property bool shown: true
        property string glyph: "|"
        property color glyph_color: Theme.theme_primary
        readonly property bool tick: Style.bar_separator === "tick"
        readonly property bool glyph_drawn: !root.dq && Style.bar_separator === ""

        visible: sep.shown && (sep.tick || sep.glyph_drawn)
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: sep.tick ? 3 : glyph_text.implicitWidth
        implicitHeight: sep.tick ? Style.bar_font_size + 2 : glyph_text.implicitHeight
        width: implicitWidth
        height: implicitHeight

        Rectangle {
            visible: sep.tick
            anchors.fill: parent
            color: Style.bar_tick_color
        }

        Text {
            id: glyph_text
            visible: !sep.tick
            anchors.centerIn: parent
            text: sep.glyph
            color: sep.glyph_color
            font.family: Style.bar_font_family
            style: Style.bar_text_style
            styleColor: Style.bar_glow_color
            font.pixelSize: Style.bar_font_size
            font.capitalization: Style.bar_capitalization
            font.letterSpacing: Style.bar_letter_spacing
        }
    }

    readonly property bool date_shown: !root.compact && !root.capsule && !root.on_accent && !root.vertical

    Divider {
        shown: root.date_shown
        glyph: root.lualine ? "\u00b7" : "|"
        glyph_color: root.lualine || root.horizon ? Style.text_muted : Theme.theme_primary
    }

    Text {
        visible: !root.compact && !root.capsule && !root.on_accent && !root.dq && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        text: root.date_text
        color: root.on_accent ? Qt.alpha(root.ink, 0.75) : root.lualine || root.horizon ? Style.text_dim : Style.bar_clock_date_fg.a > 0 ? Style.bar_clock_date_fg : Style.bar_fg
        font.family: Style.bar_font_family
        style: Style.bar_text_style
        styleColor: Style.bar_glow_color
        font.pixelSize: root.horizon ? Style.bar_font_size - 2 : Style.bar_font_size
        font.capitalization: Style.bar_capitalization
        font.letterSpacing: Style.bar_letter_spacing
    }

    // Carries the bar text's font, tabular digits included, to the meeting marker.
    Text {
        id: marker_font
        visible: false
        font.family: Style.bar_font_family
        font.pixelSize: Style.bar_font_size
        font.letterSpacing: Style.bar_letter_spacing
        font.capitalization: Style.bar_capitalization
        font.features: { "tnum": 1 }
    }

    Text {
        visible: root.dq && !root.compact && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        text: "  " + Qt.formatDateTime(root.shifted, "MMM d").toUpperCase()
        color: Theme.theme_secondary
        font: time_label.font
    }

    // nes: the marker would otherwise sit against the Dragon Quest date.
    Item {
        id: dq_gap
        visible: root.dq && !root.compact && !root.vertical && meeting_marker.visible
        width: Math.ceil(dq_gap_metrics.advanceWidth)
        height: 1
    }

    TextMetrics {
        id: dq_gap_metrics
        font: time_label.font
        text: " "
    }

    Divider {
        id: marker_separator
        shown: Style.bar_meeting_separator && meeting_marker.visible && root.date_shown
        glyph: "|"
        glyph_color: Theme.theme_primary
    }

    Marker.MeetingMarker {
        id: meeting_marker
        visible: root.meeting_shown && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        minutes: root.meeting_minutes
        in_meeting: CalendarState.in_meeting
        upcoming: root.chip_shown
        progress: root.meeting_progress
        on_accent: root.on_accent
        ink: root.ink
        text_font: marker_font.font
    }

    Text {
        visible: Style.bar_clock_brackets.a > 0 && !root.capsule && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        text: "]"
        color: Style.bar_clock_brackets
        font: time_label.font
    }

    // Popups sized from the clock island ignore the room the marker takes, so a meeting does not widen them.
    readonly property real calendar_room: {
        if (!meeting_marker.visible) return 0;
        const extras = [marker_separator, dq_gap].filter(item => item.visible);
        return extras.reduce((sum, item) => sum + item.width + root.spacing, meeting_marker.width + root.spacing);
    }

    Binding {
        target: root.island ? root.island.parent : null
        property: "popup_trim"
        value: root.calendar_room
    }
}
