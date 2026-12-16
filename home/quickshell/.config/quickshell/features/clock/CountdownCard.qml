import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.grid

// The clock popup's countdown card, drawn with the grid calendar: a GridTile box with the meeting's time, title and a status word, a 15-block
// gauge (one block per minute of the lead-in) and a scale line. Every input is a plain property so a shot with fake
// values checks it; the caller (ClockPopup) reads the calendar and decides the words.
Item {
    id: root

    property string time_text: ""
    property string title_text: ""
    // "In", "Now" or empty, drawn small before value_text (in caps where the style sets label_caps).
    property string tag_text: ""
    // "12m", "5h 27m", "Ends 10:00" or empty.
    property string value_text: ""
    // 0-1 of the lead-in used; the gauge lights one block per 1/15.
    property real progress: 0
    property bool mark_last: false
    // Nothing is counting down: the words and the empty blocks draw at the faint ink.
    property bool dim: false
    // A line in place of the scale, e.g. "Counts down from 09:15"; empty draws the scale.
    property string foot_text: ""
    readonly property var scale_labels: ["-15", "-10", "-5", "Start"]

    readonly property color fg: root.dim ? Style.text_dim : Style.text_fg
    readonly property int pad: 12

    implicitHeight: column.implicitHeight + root.pad * 2 - 4 + 2 * tile.ring

    // "59m" under an hour, then hours and padded minutes ("1h 01m", "5h 27m").
    function minutes_text(total) {
        if (total < 60) return total + "m";
        const m = total % 60;
        return Math.floor(total / 60) + "h " + (m < 10 ? "0" : "") + m + "m";
    }

    GridTile {
        id: tile
        anchors.fill: parent
        line_color: Style.hairline.a > 0 ? Style.hairline : Style.frame_border_color
        kind: "countdown"
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: root.pad + tile.ring
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                visible: root.time_text !== ""
                text: root.time_text
                color: Style.text_dim
                font.family: Style.number_font
                font.pixelSize: Style.fs(-2)
            }

            Text {
                Layout.fillWidth: true
                text: Style.grid_all_cased(root.title_text)
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: Text.ElideRight
                color: root.fg
                font.family: Style.font_family
                font.pixelSize: Style.fs(-1)
            }

            Text {
                visible: root.tag_text !== ""
                text: Style.grid_cased(root.tag_text)
                color: Style.text_dim
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: Style.grid_tracking / 2
            }

            Text {
                visible: root.value_text !== ""
                text: Style.grid_cased(root.value_text)
                color: root.fg
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(2)
            }
        }

        GridGauge {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(Style.px(16))
            kind: "countdown"
            mode: "blocks"
            blocks: 15
            value: root.progress
            mark_last: root.mark_last
        }

        Text {
            visible: root.foot_text !== ""
            text: Style.grid_sub_cased(root.foot_text)
            color: Style.text_dim
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: Style.grid_sub_tracking / 2
        }

        RowLayout {
            visible: root.foot_text === ""
            Layout.fillWidth: true
            spacing: 0

            Repeater {
                model: root.scale_labels

                RowLayout {
                    id: tick
                    required property string modelData
                    required property int index
                    Layout.fillWidth: tick.index < root.scale_labels.length - 1
                    spacing: 0

                    Text {
                        text: Style.grid_cased(tick.modelData)
                        color: Style.text_dim
                        font.family: Style.grid_label_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: Style.grid_tracking / 2
                    }

                    Item {
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
