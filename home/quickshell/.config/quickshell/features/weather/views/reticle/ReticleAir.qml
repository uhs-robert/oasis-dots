import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.weather
import "ReticleStacks.js" as Stacks

// Hourly's Air sub-view in Reticle: the next 24 hours as the same block stacks, filled to the hour's AQI and colored by
// its band. The air feed carries only the AQI, so each hour's glyph and rain chance come from the forecast hour of
// the same date and hour. Three pollutant cards sit above the stacks and follow the cursor hour. h/l move the hour cursor.
Item {
    id: root

    property int hour_cursor: 0
    // Called with the clicked hour index; the popup owns hour_cursor, so clicks report up rather than assign it locally.
    property var on_select: function (i) {}

    readonly property var slice: WeatherState.aq_hours.slice(0, 24)
    // The cursor is shared with the longer hourly range, so it is clamped to these 24 hours.
    readonly property int cursor_index: Math.max(0, Math.min(root.slice.length - 1, root.hour_cursor))
    readonly property var cursor_row: root.slice[root.cursor_index]
    readonly property real full_scale: Stacks.range_of(Stacks.air, root.slice.map(r => r.aqi), 0).hi

    // The current reading is fresher than the first forecast hour, so the NOW hour takes the pollutants from it.
    // A pollutant the current feed omitted falls back to the hour's own row (a dash when that has none either), never a 0.
    readonly property var pollutants: {
        const row = root.cursor_row || {};
        const cur = root.cursor_index === 0 ? WeatherState.aq_current : null;
        if (!cur) return row;
        const missing = cur.missing || [];
        const pick = k => missing.includes(k) ? (row[k] === undefined ? null : row[k]) : cur[k];
        return { pm25: pick("pm25"), pm10: pick("pm10"), ozone: pick("ozone") };
    }
    readonly property var items: root.slice.map((r, i) => {
        const hr = WeatherState.hours.find(h => h.date === r.date && h.hour === r.hour);
        return {
            code: hr ? hr.code : -1,
            is_day: hr ? hr.is_day : true,
            frac: Stacks.fraction(r.aqi, { lo: 0, hi: root.full_scale }),
            text: Stacks.value_text(Stacks.air, r.aqi),
            color: WeatherState.aqi_color(r.aqi),
            pop: hr ? hr.pop : -1,
            label: i === 0 ? "NOW" : WeatherState.format_hour(new Date(r.dt)).replace(" ", "").toUpperCase()
        };
    })

    Text {
        anchors.centerIn: parent
        visible: !WeatherState.aq_has_data
        text: WeatherState.aq_loading ? "LOADING" : "AIR QUALITY UNAVAILABLE"
        color: Style.text_dim
        font.family: Style.font_family
        font.pixelSize: Style.fs(-3)
        font.letterSpacing: Style.label_spacing
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        visible: WeatherState.aq_has_data

        ReticlePollutants {
            Layout.fillWidth: true
            reading: root.pollutants
        }

        ReticleHourStacks {
            Layout.fillWidth: true
            Layout.fillHeight: true
            items: root.items
            cursor: root.cursor_index
            on_select: i => root.on_select(i)
            span: 8
            value_step: -2
            label_step: -4
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.cursor_row ? "SELECTED  " + (root.cursor_index === 0 ? "NOW" : WeatherState.format_hour(new Date(root.cursor_row.dt)).toUpperCase()) + "  AQI " + root.cursor_row.aqi + "  " + WeatherState.aqi_band(root.cursor_row.aqi).label.toUpperCase() : ""
            color: Style.text_muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: Style.label_spacing
        }
    }
}
