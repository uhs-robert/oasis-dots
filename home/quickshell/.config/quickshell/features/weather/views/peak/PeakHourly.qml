import QtQuick
import QtQuick.Layouts
import qs.core
import qs.theme
import qs.features.weather
import "PeakStacks.js" as Stacks

// Hourly in Peak: twelve block stacks, one per hour, the value over each stack and the rain chance under it.
// sub: 0 temp, 1 precip (amount), 2 wind, 3 UV, 4 humidity. h/l move the hour cursor and the window slides with it.
Item {
    id: root

    property int hour_cursor: 0
    property int sub: 0
    // Called with the clicked hour index; the popup owns hour_cursor, so clicks report up rather than assign it locally.
    property var on_select: function (i) {}
    // The popup binds these for every hourly view; the window follows the cursor, so scrolling is not used.
    property real scroll_x: 0
    property var on_scroll: function (x) {}

    readonly property var sub_names: ["TEMP", "PRECIP", "WIND", "UV", "HUMID"]
    // Heavy rain in the forecast's own unit, so amount text and the stack agree in mm and inches.
    readonly property real precip_full_scale: WeatherState.metric ? 5 : 0.2

    readonly property var rows: WeatherState.hours
    readonly property var range: Stacks.range_of(root.sub, root.rows.map(r => Stacks.value_of(root.sub, r)), root.precip_full_scale)
    readonly property var items: root.rows.map((r, i) => ({
        code: r.code,
        is_day: r.is_day,
        frac: Stacks.fraction(Stacks.value_of(root.sub, r), root.range),
        text: Stacks.value_text(root.sub, Stacks.value_of(root.sub, r)),
        pop: r.pop,
        label: i === 0 ? "NOW" : WeatherState.format_hour(new Date(r.dt)).replace(" ", "").toUpperCase()
    }))
    readonly property var cursor_row: root.rows[root.hour_cursor]

    function block_color(f) {
        const v = root.range.lo + (root.range.hi - root.range.lo) * f;
        if (root.sub === 0) return WeatherState.temp_color(v);
        if (root.sub === 1) return Theme.info;
        if (root.sub === 2) return Style.pal.cyan;
        if (root.sub === 3) return WeatherState.uv_color(v);
        return Style.pal.blue;
    }

    // The window slides with the cursor on its own; these keep the popup's calls to every hourly view valid.
    function scroll_to_cursor() {}
    function request_scroll() {}

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        PeakHourStacks {
            Layout.fillWidth: true
            Layout.fillHeight: true
            items: root.items
            cursor: root.hour_cursor
            color_at: root.block_color
            on_select: i => root.on_select(i)
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.cursor_row ? "SELECTED  " + (root.hour_cursor === 0 ? "NOW" : WeatherState.format_hour(new Date(root.cursor_row.dt)).toUpperCase()) + "  " + root.cursor_row.cond.toUpperCase() : ""
            color: Style.text_muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: Style.label_spacing
        }
    }
}
