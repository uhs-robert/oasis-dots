import QtQuick
import qs.theme

// Terminal's grid_clock_art: the time as tmux clock-mode block digits, three cells wide and five high, with the seconds in small text beside them.
Row {
    id: root

    property var head: null

    readonly property real cell: Math.round(Style.px(7))
    readonly property string time: root.head ? root.head.digits : ""
    readonly property string hour_minute: root.time.length > 5 ? root.time.substring(0, 5) : root.time
    readonly property string seconds: root.time.length > 5 ? root.time.substring(5) : ""
    readonly property var glyphs: ({
        "0": "111101101101111", "1": "010110010010111", "2": "111001111100111", "3": "111001111001111", "4": "101101111001001",
        "5": "111100111001111", "6": "111100111101111", "7": "111001001001001", "8": "111101111101111", "9": "111101111001111", ":": "000010000010000"
    })

    spacing: root.cell

    Repeater {
        model: root.hour_minute.replace(/[^0-9:]/g, "").split("")

        Grid {
            id: glyph

            required property string modelData

            columns: 3

            Repeater {
                model: 15

                Rectangle {
                    required property int index

                    width: root.cell
                    height: root.cell
                    color: (root.glyphs[glyph.modelData] || "")[index] === "1" ? Style.text_strong : "transparent"
                }
            }
        }
    }

    Text {
        anchors.bottom: parent.bottom
        text: root.seconds
        textFormat: Text.PlainText
        color: Style.text_muted
        font.family: Style.font_family
        font.pixelSize: Style.fs(-1)
    }
}
