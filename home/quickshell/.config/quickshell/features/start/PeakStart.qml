pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.popups.frames
import qs.styles.peak.widgets as Peak

// Peak's Start view: Apps and Settings as wide launch rows (glyph box, label, hint, key box), a SESSION label, then
// one row of four tall buttons for the Power actions, Power Off with a red edge. A view over StartPopup's state: the
// popup keeps the keys and the cursor (`selected` counts the two launch rows first), and a click calls `picked`.
PeakSystemBody {
    id: root

    property var labels: []
    property var keys: []
    property var glyphs: []
    property int selected: 0
    readonly property var hints: ["Search and launch", ""]

    signal picked(int index)

    Repeater {
        model: 2

        Item {
            id: launch
            required property int index

            readonly property bool chosen: launch.index === root.selected
            readonly property bool inverted: launch.chosen && Style.selection_inverse
            // Apps is the main action, so its row is the bigger one (start-C: 72 and 62 px rows, 44 and 36 px glyph boxes).
            readonly property bool main_row: launch.index === 0

            Layout.fillWidth: true
            implicitHeight: Math.round(Style.px(launch.main_row ? 72 : 62))

            Rectangle {
                anchors.fill: parent
                color: launch.chosen ? Style.selection_bg : "transparent"
                border.width: 1
                border.color: launch.chosen ? Style.text_accent : area.containsMouse ? Style.text_fg : Qt.alpha(Style.text_fg, 0.4)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Math.round(Style.px(10))
                anchors.rightMargin: Math.round(Style.px(10))
                spacing: Math.round(Style.px(12))

                Rectangle {
                    Layout.preferredWidth: Math.round(Style.px(launch.main_row ? 44 : 36))
                    Layout.preferredHeight: Math.round(Style.px(launch.main_row ? 44 : 36))
                    color: "transparent"
                    border.width: 1
                    border.color: launch.inverted ? Style.selection_fg : Qt.alpha(Style.text_fg, 0.4)

                    Text {
                        anchors.centerIn: parent
                        text: root.glyphs[launch.index] || ""
                        color: launch.inverted ? Style.selection_fg : Style.text_fg
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(5)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(Style.px(2))

                    Text {
                        // fillWidth with a left alignment: a lone label (Settings, no hint) otherwise centres in the column.
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: root.labels[launch.index] || ""
                        color: launch.inverted ? Style.selection_fg : Style.text_fg
                        font.family: Style.title_font_family
                        font.pixelSize: Style.fs(launch.main_row ? 2 : 1)
                    }

                    Text {
                        Layout.alignment: Qt.AlignLeft
                        visible: root.hints[launch.index] !== ""
                        text: (root.hints[launch.index] || "").toUpperCase()
                        color: launch.inverted ? Style.selection_fg : Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: 1
                    }
                }

                Rectangle {
                    Layout.preferredWidth: Math.round(Style.px(16))
                    Layout.preferredHeight: Math.round(Style.px(16))
                    color: "transparent"
                    border.width: 1
                    border.color: launch.inverted ? Style.selection_fg : Qt.alpha(Style.text_fg, 0.4)

                    Text {
                        anchors.centerIn: parent
                        text: root.keys[launch.index] || ""
                        color: launch.inverted ? Style.selection_fg : Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-4)
                    }
                }
            }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.picked(launch.index)
            }
        }
    }

    PeakSectionLabel {
        label: "Session"
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Repeater {
            model: Math.max(0, root.labels.length - 2)

            Peak.KeyedButton {
                id: session
                required property int index

                readonly property int slot: session.index + 2

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                tall: true
                key: root.keys[session.slot] || ""
                glyph: root.glyphs[session.slot] || ""
                label: root.labels[session.slot] || ""
                focused: session.slot === root.selected
                // Power Off is the last action, the one that ends the session.
                edge: session.slot === root.labels.length - 1 ? Style.pal.error : "transparent"
                onActivated: root.picked(session.slot)
            }
        }
    }
}
