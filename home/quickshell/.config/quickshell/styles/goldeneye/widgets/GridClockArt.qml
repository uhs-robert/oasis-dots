import QtQuick
import qs.theme
import "../Watch.js" as W

// Goldeneye's grid_clock_art: the calendar head's time in seven-segment digits with the date under them (`takes_date`
// hides the head's own date).
Column {
    id: root

    property var head: null
    readonly property bool takes_date: true

    spacing: 6

    Text {
        text: root.head ? root.head.digits : ""
        color: Style.wk.lit
        font.family: W.digit_font
        font.pixelSize: 24
    }

    Text {
        width: Math.min(implicitWidth, Style.px(220))
        elide: Text.ElideRight
        text: root.head ? root.head.date_text : ""
        color: Style.text_muted
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-3)
        font.letterSpacing: Style.grid_sub_tracking
    }
}
