import QtQuick
import qs.theme
import qs.styles.goldeneye as Watch
import "../Watch.js" as W

// Goldeneye's grid_clock_art: the calendar head's watch dial, 60 px, beside the time in seven-segment digits. The dial shows the
// minute hand and ticks seconds only on AC, as the native clock popup's ClockFace does.
Item {
    id: root

    property var head: null

    readonly property date now: root.head ? root.head.popup.title_now : new Date()
    readonly property real k: face.panel_item.height / 485

    implicitHeight: 60
    implicitWidth: face.width + 10 + digits.implicitWidth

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
        anchors.verticalCenter: parent.verticalCenter
        text: root.head ? root.head.digits : ""
        color: Style.wk.lit
        font.family: W.digit_font
        font.pixelSize: 24
    }
}
