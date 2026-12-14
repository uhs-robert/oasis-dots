pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.menu
import qs.features.popups.frames
import "ReticleTray.js" as Pt

// The tray's inline app menu, listed under the app list or icon grid in place of the native flyout, for both popup
// layouts. A view over TrayPopup: `rows` is its list of { text, separator, enabled, check, checked, submenu }, built from
// TrayMenu's opener for the item, and the popup keeps the cursor and the keys. A selectable row shows a number key (1 to
// 9) or a chevron when it opens a submenu, which the popup shows in the native flyout. `classic` draws the rows like the
// classic popup's app rows (MenuRow in the popup's style); otherwise they are Reticle's boxed rows.
ColumnLayout {
    id: root

    property string title: ""
    property var rows: []
    property int selected: -1
    property bool classic: false
    // The classic popup's style block, as the popup's own rows read it.
    property var st: Style

    signal activated(int index)

    spacing: Math.round(Style.px(2))

    ReticleSectionLabel {
        visible: !root.classic
        label: root.title
    }

    Text {
        visible: root.classic
        Layout.fillWidth: true
        Layout.topMargin: 4
        elide: Text.ElideRight
        text: root.title
        color: root.st.text_dim
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
    }

    // The delegate for a row, so the popup can scroll it into view.
    function row_item(index) {
        return rows_repeater.itemAt(index);
    }

    Repeater {
        id: rows_repeater
        model: root.rows

        Item {
            id: row
            required property var modelData
            required property int index

            readonly property bool picked: row.index === root.selected
            readonly property bool inverted: row.picked && Style.selection_inverse
            readonly property int number: Pt.row_number(root.rows, row.index)
            readonly property color ink: row.inverted ? Style.selection_fg : row.modelData.enabled ? Style.text_fg : Style.text_dim

            Layout.fillWidth: true
            implicitHeight: row.modelData.separator ? Math.round(Style.px(10)) : root.classic ? Math.round(Style.px(26)) : Math.round(Style.px(30))

            Rectangle {
                visible: row.modelData.separator
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: Qt.alpha(Style.text_fg, 0.22)
            }

            Rectangle {
                anchors.fill: parent
                visible: row.picked && !root.classic
                color: Style.selection_bg
                border.width: 1
                border.color: Style.text_accent
            }

            RowLayout {
                visible: !row.modelData.separator && !root.classic
                anchors.fill: parent
                anchors.leftMargin: Math.round(Style.px(10))
                anchors.rightMargin: Math.round(Style.px(8))
                spacing: Math.round(Style.px(8))

                // A check or radio mark in a fixed slot, so labels line up whether or not the menu has any.
                Text {
                    Layout.preferredWidth: Math.round(Style.px(14))
                    horizontalAlignment: Text.AlignHCenter
                    text: row.modelData.check === "radio" ? (row.modelData.checked ? "●" : "○") : row.modelData.check === "box" ? (row.modelData.checked ? "■" : "□") : ""
                    visible: root.rows.some(r => r.check !== "")
                    color: row.inverted ? Style.selection_fg : Style.text_accent
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-2)
                }

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: row.modelData.text
                    color: row.ink
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-1)
                }

                Text {
                    visible: row.modelData.submenu
                    text: "›"
                    color: row.ink
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(1)
                }

                Rectangle {
                    visible: row.number > 0
                    implicitWidth: Math.round(Style.px(16))
                    implicitHeight: Math.round(Style.px(16))
                    color: "transparent"
                    border.width: 1
                    border.color: row.inverted ? Style.selection_fg : Qt.alpha(Style.text_fg, 0.4)

                    Text {
                        anchors.centerIn: parent
                        text: row.number
                        color: row.inverted ? Style.selection_fg : Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-4)
                    }
                }
            }

            MenuRow {
                id: classic_row
                visible: root.classic && !row.modelData.separator
                anchors.fill: parent
                selected: row.picked
                key: row.number > 0 ? String(row.number) : ""

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6 + classic_row.inset
                    anchors.rightMargin: 6 + classic_row.key_space
                    spacing: 8

                    Text {
                        Layout.preferredWidth: 12
                        horizontalAlignment: Text.AlignHCenter
                        text: row.modelData.check === "radio" ? (row.modelData.checked ? "●" : "○") : row.modelData.check === "box" ? (row.modelData.checked ? "■" : "□") : ""
                        visible: root.rows.some(r => r.check !== "")
                        color: classic_row.fg(root.st.text_accent)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-2)
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: row.modelData.text
                        color: classic_row.fg(row.modelData.enabled ? root.st.text_fg : root.st.text_dim)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-1)
                    }

                    Text {
                        visible: row.modelData.submenu
                        text: "›"
                        color: classic_row.fg(root.st.text_fg)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(1)
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: !row.modelData.separator && row.modelData.enabled
                onClicked: root.activated(row.index)
            }
        }
    }
}
