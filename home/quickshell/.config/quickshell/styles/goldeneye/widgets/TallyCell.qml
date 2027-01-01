import QtQuick
import qs.theme
import "../Watch.js" as Watch

// One cell of a status board's tally: `count` in seven-segment digits over its `label`, both in `tone`. An `alarmed`
// cell lights its frame red.
CutFrame {
    id: root

    property int count: 0
    property string label: ""
    property color tone: Style.wk.dim
    property bool alarmed: false
    property var st: Style

    line: root.alarmed ? Style.pal.error : Qt.alpha(Style.wk.mid, 0.4)
    fill: root.alarmed ? Qt.alpha(Style.pal.error, 0.12) : "transparent"

    Column {
        anchors.centerIn: parent
        spacing: 5

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: String(root.count).padStart(2, "0")
            color: root.tone
            font.family: Watch.digit_font
            font.pixelSize: root.st.fs(8)
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: root.label
            color: root.tone
            font.family: Watch.mono_font
            font.pixelSize: root.st.fs(-5)
            font.letterSpacing: 1
        }
    }
}
