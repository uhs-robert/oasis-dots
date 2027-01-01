import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.goldeneye.widgets as Goldeneye
import "../../styles/goldeneye/Watch.js" as W
import "BoardRows.js" as Rows

// GoldenEye's header of the Details and join views: the network's file tile beside its signal tile.
RowLayout {
    id: root

    property var st: Style
    property string state_word: ""
    property string name: ""
    // 0 to 1.
    property real strength: 0
    property string security: ""
    property string band: ""

    readonly property bool linked: root.state_word === "Connected"

    spacing: 6

    component Label: Text {
        textFormat: Text.PlainText
        color: Style.wk.soft
        font.family: W.mono_font
        font.pixelSize: root.st.fs(-4)
        font.letterSpacing: 2
    }

    // A Layout sizes these Items, not their frames: a Shape takes its implicit size from its own path.
    Item {
        Layout.fillWidth: true
        implicitHeight: file_column.implicitHeight + Style.px(20)

        Goldeneye.CutFrame {
            anchors.fill: parent
            line: Qt.alpha(Style.wk.mid, 0.4)
        }

        ColumnLayout {
            id: file_column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.px(12)
            anchors.rightMargin: Style.px(12)
            spacing: 4

            Label {
                text: root.linked ? "LINK SECURE" : root.state_word.toUpperCase()
                color: root.linked ? Style.text_accent : Style.wk.soft
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.name.toUpperCase()
                color: Style.wk.lit
                font.family: W.mono_font
                font.pixelSize: root.st.fs(1)
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 18

                Goldeneye.ReadoutLine {
                    visible: root.security !== ""
                    label: "SECURITY"
                    text: root.security.toUpperCase()
                }

                Goldeneye.ReadoutLine {
                    visible: root.band !== ""
                    label: "BAND"
                    text: root.band.toUpperCase()
                }

                Item {
                    Layout.fillWidth: true
                }
            }
        }
    }

    Item {
        Layout.preferredWidth: Style.px(150)
        Layout.fillHeight: true

        Goldeneye.CutFrame {
            anchors.fill: parent
            line: Qt.alpha(Style.wk.mid, 0.4)
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.px(12)
            anchors.rightMargin: Style.px(12)
            spacing: 5

            Label {
                text: "SIGNAL"
            }

            Row {
                spacing: 6

                Text {
                    id: digits
                    text: String(Rows.percent(root.strength))
                    color: Style.wk.lit
                    font.family: W.digit_font
                    font.pixelSize: root.st.fs(9)
                }

                Text {
                    anchors.baseline: digits.baseline
                    text: "%"
                    color: Style.wk.mid
                    font.family: W.mono_font
                    font.pixelSize: root.st.fs(0)
                }
            }

            Goldeneye.PlateMeter {
                width: parent.width
                height: Style.px(9)
                slant: 0.4
                notched: false
                value: root.strength
            }
        }
    }
}
