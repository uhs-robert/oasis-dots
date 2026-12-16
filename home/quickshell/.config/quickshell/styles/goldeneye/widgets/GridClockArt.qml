import QtQuick
import qs.theme
import qs.styles.goldeneye as Watch
import "../Watch.js" as W

// Goldeneye's grid_clock_art: the calendar head's watch dial, 60 px, beside the time in seven-segment digits with the
// date under them (`takes_date` hides the head's own date). The dial shows the minute hand and ticks seconds only on AC, as the native clock popup's ClockFace does.
Item {
    id: root

    property var head: null
    readonly property bool takes_date: true

    readonly property date now: root.head ? root.head.popup.title_now : new Date()
    readonly property real k: face.panel_item.height / 485

    implicitHeight: 60
    implicitWidth: face.width + 10 + Math.max(digits.implicitWidth, date.width)

    DialFace {
        id: face
        width: 60

        Watch.WatchHands {
            x: face.panel_item.width / 2 - 510 * root.k
            y: face.panel_item.height / 2 - 360 * root.k
            scale: root.k
            transformOrigin: Item.TopLeft
            now: root.now
            show_seconds: false
        }
    }

    Text {
        id: digits
        anchors.left: face.right
        anchors.leftMargin: 10
        anchors.bottom: parent.verticalCenter
        anchors.bottomMargin: 1
        text: root.head ? root.head.digits : ""
        color: Style.wk.lit
        font.family: W.digit_font
        font.pixelSize: 24
    }

    Text {
        id: date
        width: Math.min(implicitWidth, Style.px(220))
        elide: Text.ElideRight
        anchors.left: digits.left
        anchors.top: parent.verticalCenter
        anchors.topMargin: 5
        text: root.head ? root.head.date_text : ""
        color: Style.text_muted
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-3)
        font.letterSpacing: Style.grid_sub_tracking
    }
}
