import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.reticle.widgets
import qs.features.weather
import qs.features.weather.views.shared

// One day as a Reticle column: its glyph, the high and low, the temperature range as a stack of square blocks on the
// week's scale, the rain chance as a five-block readout and the day label. The selected day takes a solid accent outline.
// Wind, UV and Sunshine fill one stack from the foot, as MemCardDayColumn does.
Item {
    id: root

    property var day: null
    property int day_index: 0
    property string label: ""
    property bool selected: false
    property real col_w: 0
    // The week's coldest low and warmest high, shared by every column so ranges compare across days.
    property real scale_min: 0
    property real scale_max: 1
    // 0 temp and rain; 1 wind, 2 UV, 3 sunshine fill one stack. wind_max is the week's strongest gust.
    property int sub: 0
    property real wind_max: 1

    readonly property bool has_day: !!root.day
    readonly property real temp_lo: root.has_day ? root.day.min : 0
    readonly property real temp_hi: root.has_day ? root.day.max : 0
    readonly property int pop: root.has_day ? Math.max(0, Math.min(100, root.day.pop || 0)) : 0
    readonly property int rain_blocks: 5
    readonly property int rain_used: Math.ceil(root.pop * root.rain_blocks / 100)

    readonly property var uv_short: ({ "Moderate": "MOD", "Very High": "V.HIGH", "Extreme": "EXT" })

    // The stat stack's fill (0-1), the figure over it, its footnote and its block colors.
    readonly property var stat: {
        const d = root.day;
        if (!d) return { fill: 0, value: "", foot: "", color_at: f => Style.pal.cyan };
        if (root.sub === 1) return { fill: d.wind_speed_max / root.wind_max, value: String(Math.round(d.wind_speed_max)), foot: "G" + Math.round(d.wind_gusts_max) + " " + WeatherState.compass_label(d.wind_dir), color_at: f => Style.pal.cyan };
        if (root.sub === 2) {
            const band = WeatherState.uv_band(d.uv_max).label;
            return { fill: d.uv_max / 12, value: d.uv_max.toFixed(1), foot: (root.uv_short[band] || band).toUpperCase(), color_at: f => WeatherState.uv_color(f * 12) };
        }
        return { fill: d.sunshine_hours / 14, value: d.sunshine_hours.toFixed(1), foot: "HRS", color_at: f => Style.pal.yellow };
    }

    function scale_pos(v) {
        return (v - root.scale_min) / Math.max(0.01, root.scale_max - root.scale_min);
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        color: root.selected ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.selected ? Style.selection_border : Style.frame_border_color
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 5
        spacing: 3

        WeatherIcon {
            Layout.alignment: Qt.AlignHCenter
            size: Math.max(18, Math.min(30, root.col_w - 20))
            code: root.has_day ? root.day.code : 0
            is_day: true
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.sub === 0 ? (root.has_day ? Math.round(root.temp_hi) + "°" : "") : root.stat.value
            color: root.sub === 0 ? WeatherState.temp_color(root.temp_hi) : root.stat.color_at(Math.min(1, root.stat.fill))
            font.family: Style.font_family
            font.pixelSize: Style.fs(1)
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.sub === 0 ? (root.has_day ? Math.round(root.temp_lo) + "°" : "") : root.stat.foot
            color: root.sub === 0 ? WeatherState.temp_color(root.temp_lo) : Style.text_muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-4)
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            BlockStack {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(8, Math.min(18, root.col_w * 0.28))
                height: parent.height
                low: root.sub === 0 ? root.scale_pos(root.temp_lo) : 0
                high: root.sub === 0 ? root.scale_pos(root.temp_hi) : root.stat.fill
                zero_empty: root.sub > 0
                selected: root.selected
                accent: Style.text_primary
                ink: Style.text_fg
                block_color: root.sub === 0 ? (f => WeatherState.temp_color(root.scale_min + (root.scale_max - root.scale_min) * f)) : root.stat.color_at
            }
        }

        Row {
            visible: root.sub === 0
            Layout.alignment: Qt.AlignHCenter
            spacing: 2

            Repeater {
                model: root.rain_blocks

                Rectangle {
                    id: rain_block
                    required property int index
                    readonly property bool is_used: rain_block.index < root.rain_used

                    width: Math.max(3, Math.min(8, (root.col_w - 24) / root.rain_blocks - 2))
                    height: width
                    color: rain_block.is_used ? Qt.alpha(Theme.info, root.selected ? 1 : 0.75) : "transparent"
                    border.width: 1
                    border.color: rain_block.is_used ? Qt.lighter(Theme.info, 1.3) : Style.frame_border_color
                }
            }
        }

        Text {
            visible: root.sub === 0
            Layout.alignment: Qt.AlignHCenter
            text: root.pop + "%"
            color: root.pop > 0 ? Theme.info : Style.text_muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-5)
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.label.toUpperCase()
            color: root.selected ? Style.text_primary : Style.text_fg
            font.family: Style.font_family
            font.pixelSize: Style.fs(-4)
            font.letterSpacing: Style.label_spacing
        }
    }
}
