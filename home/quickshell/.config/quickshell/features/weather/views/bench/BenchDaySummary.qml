import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.weather

// Under the Daily boxes: the selected day spelled out, and the key that opens its hours.
ColumnLayout {
    id: root

    property var day: null

    spacing: 4

    BenchRule {
        label: root.day ? root.day.weekday.toUpperCase() : ""
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        BenchText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: root.day ? root.day.cond.toUpperCase() : ""
        }

        BenchText {
            text: root.day ? root.day.precip.toFixed(2) + (WeatherState.metric ? " MM" : " IN") : ""
        }

        BenchText {
            text: root.day ? "SUN " + (WeatherState.fmt_hm(root.day.sunrise) || "—").toUpperCase() + "–" + (WeatherState.fmt_hm(root.day.sunset) || "—").toUpperCase() : ""
        }

        BenchText {
            text: "↵ HOURLY"
            color: Style.section_fg
        }
    }
}
