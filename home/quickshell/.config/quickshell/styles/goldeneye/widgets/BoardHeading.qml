import QtQuick
import QtQuick.Layouts
import qs.theme
import "../Watch.js" as Watch

// The heading over a group of a status board's table: a square and `word` in `tone`, a rule, and an optional `note`.
RowLayout {
    id: root

    property string word: ""
    property string note: ""
    property color tone: Style.wk.soft
    property var st: Style

    spacing: 6

    Rectangle {
        Layout.preferredWidth: 6
        Layout.preferredHeight: 6
        color: root.tone
    }

    Text {
        textFormat: Text.PlainText
        text: root.word
        color: root.tone
        font.family: Watch.head_font
        font.pixelSize: root.st.fs(-6)
        font.letterSpacing: 2
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Qt.alpha(root.tone, 0.35)
    }

    Text {
        visible: root.note !== ""
        textFormat: Text.PlainText
        text: root.note
        color: Style.wk.mid
        font.family: Watch.mono_font
        font.pixelSize: root.st.fs(-4)
        font.letterSpacing: 1
    }
}
