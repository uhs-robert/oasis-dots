pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.grid
import qs.features.audio

// One day as a tile with a small block per event: a cell of the month grid, or with `in_strip` of the timeline's week
// strip, which names its weekday. A click opens the day.
Item {
    id: root

    property var popup: null
    property var date: null
    property bool in_month: true
    property bool in_strip: false
    // The strip's cells differ by a pixel, so it hands each the narrowest width for the whole strip to stack together.
    property real fit_width: root.width

    readonly property bool chosen: root.popup.is_same_day(root.date, root.popup.selected)
    // Not popup.today, which stands still while the popup is open over a midnight.
    readonly property bool is_today: root.popup.is_same_day(root.date, root.popup.now_date)
    readonly property bool inverted: root.chosen && Style.selection_inverse
    readonly property int event_count: root.popup.agenda_on ? CalendarState.events_on(root.date).length : 0
    readonly property real text_left: Math.round(Style.px(6))
    // At a large text size the weekday and the number do not fit on one line, so the number goes under it. Measured on
    // the widest of each.
    readonly property bool stacked: root.in_strip && weekday_metrics.advanceWidth(Style.grid_cased("We")) + number_metrics.advanceWidth("00") + 2 * root.text_left + 1 > root.fit_width

    implicitHeight: Math.round(Style.px(44)) + (root.stacked ? Math.round(weekday.implicitHeight) : 0)

    FontMetrics {
        id: weekday_metrics
        font: weekday.font
    }

    FontMetrics {
        id: number_metrics
        font: number.font
    }

    opacity: CalendarState.is_synced(root.date) ? 1 : 0.4

    GridTile {
        id: tile
        anchors.fill: parent
        picked: root.chosen
        kind: "day"
        week_strip: root.in_strip
        line_color: root.chosen || root.in_month ? tile.base_line : Qt.alpha(Style.text_fg, 0.18)
    }

    Text {
        id: weekday
        visible: root.in_strip
        x: root.text_left
        y: root.stacked ? Math.round(Style.px(3)) : number.y + number.baselineOffset - baselineOffset
        text: Style.grid_cased(Qt.formatDate(root.date, "ddd").slice(0, 2))
        color: root.inverted ? Style.selection_fg : Style.text_muted
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-5)
    }

    Text {
        id: number
        x: root.in_strip && !root.stacked ? root.width - width - root.text_left : root.text_left
        y: Math.round(Style.px(4)) + (root.stacked ? weekday.implicitHeight : 0)
        text: root.date.getDate()
        color: root.inverted ? Style.selection_fg : root.is_today ? Style.pal.today : root.in_month ? Style.text_fg : Style.text_muted
        font.family: Style.number_font
        font.pixelSize: Style.fs(-2)
    }

    // One small block per event along the cell's foot, as many as fit: five in the month grid, six in the taller strip.
    Row {
        x: root.text_left
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(Style.px(5))
        spacing: 2

        Repeater {
            model: Math.min(root.in_strip ? 6 : 5, root.event_count)

            Rectangle {
                width: Math.round(Style.px(5))
                height: Math.round(Style.px(5))
                color: root.inverted ? Style.selection_fg : Style.text_accent
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.popup.select_day(root.date);
            if (root.popup.agenda_on) root.popup.enter_day();
            ThemeAudio.play("cursor");
        }
    }
}
