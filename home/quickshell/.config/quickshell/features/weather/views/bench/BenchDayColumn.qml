import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.weather
import qs.features.weather.views.shared

// One Daily day: a value, a vertical ladder on a scale shared by the week, and two readouts under it.
BenchCell {
    id: root

    property var day: null
    property string label: ""
    // 0 temp and rain, 1 wind, 2 UV, 3 sunshine.
    property int sub: 0
    property real scale_min: 0
    property real scale_max: 1
    property real wind_max: 1

    readonly property int cells: root.sub === 2 ? 11 : 10

    // Cells lit from the ladder's foot for a 0-1 share; nothing at all reads as an empty ladder.
    function filled(share) {
        return Math.round(Math.max(0, Math.min(1, share)) * root.cells) - 1;
    }

    readonly property var shown: {
        const d = root.day;
        const plain = { top: "", bottom: "", foot: "", first: 0, last: -1, mark: -1, hot: false, color: Style.meter_on };
        if (!d) return plain;
        if (root.sub === 1) return Object.assign(plain, { top: String(Math.round(d.wind_speed_max)), bottom: WeatherState.compass_label(d.wind_dir), foot: "G " + Math.round(d.wind_gusts_max), last: root.filled(d.wind_speed_max / root.wind_max), mark: root.filled(d.wind_gusts_max / root.wind_max), hot: true });
        if (root.sub === 2) return Object.assign(plain, { top: d.uv_max.toFixed(1), bottom: WeatherState.uv_band(d.uv_max).short, last: root.filled(d.uv_max / 11), color: WeatherState.uv_color(d.uv_max) });
        if (root.sub === 3) {
            const share = d.daylight_hours > 0 ? Math.round(d.sunshine_hours / d.daylight_hours * 100) + "%" : "";
            return Object.assign(plain, { top: d.sunshine_hours.toFixed(1), bottom: "HRS", foot: share, last: root.filled(d.sunshine_hours / 14), color: Style.text_accent });
        }
        return Object.assign(plain, { top: Math.round(d.max) + "°", bottom: Math.round(d.min) + "°", foot: (d.pop || 0) + "%", first: ladder.cell_of(d.min, root.scale_min, root.scale_max), last: ladder.cell_of(d.max, root.scale_min, root.scale_max), hot: true });
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 3

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 3

            BenchText {
                visible: root.selected && Style.row_cursor !== ""
                size: -7
                text: Style.row_cursor
                color: Style.caret_color
            }

            BenchText {
                text: root.label.toUpperCase()
                color: root.selected ? Style.text_accent : Style.text_muted
            }
        }

        WeatherIcon {
            Layout.alignment: Qt.AlignHCenter
            size: Style.px(30)
            code: root.day ? root.day.code : -1
        }

        BenchText {
            Layout.alignment: Qt.AlignHCenter
            size: 3
            text: root.shown.top
        }

        BenchLadder {
            id: ladder
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: true
            implicitWidth: Math.min(30, root.width - 12)
            count: root.cells
            first_lit: root.shown.first
            last_lit: root.shown.last
            mark: root.shown.mark
            hot: root.shown.hot
            on_color: root.shown.color
        }

        BenchText {
            Layout.alignment: Qt.AlignHCenter
            size: root.sub === 0 ? 3 : -4
            text: root.shown.bottom
            color: root.sub === 2 ? root.shown.color : Style.text_fg
        }

        // A space keeps the ladders the same length on a sub with nothing to say here.
        BenchText {
            Layout.alignment: Qt.AlignHCenter
            text: root.shown.foot || " "
            color: root.sub === 0 && root.day && root.day.pop > 20 ? Style.pal.info : Style.text_muted
        }
    }
}
