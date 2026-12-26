import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import qs.styles.reticle.widgets as Reticle
import "ReticleNetwork.js" as Pn

// Reticle's large network header: a small label, the name large, an address line, and the signal stair with its percent
// at the right, over a rule. With `show_toggle` the Wi-Fi switch row sits above it and a status line below, which is
// the Networks screen; the Details and join screens reuse it without the switch, under their own label.
ColumnLayout {
    id: root

    property string label: "CONNECTED"
    property string name: ""
    property string line: ""
    // 0 to 1; negative draws no stair, for a wired link.
    property real strength: -1
    property bool show_toggle: false
    property string status_text: ""
    property string no_wifi_reason: ""
    property bool wifi_enabled: false
    property bool toggle_selected: false

    signal toggle_clicked()

    spacing: Style.px(8)

    Rectangle {
        visible: root.show_toggle
        Layout.fillWidth: true
        implicitHeight: toggle.implicitHeight + Style.px(14)
        color: root.toggle_selected ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.toggle_selected ? Style.text_accent : Style.hairline

        ToggleRow {
            id: toggle
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.px(10) - toggle.pad
            anchors.rightMargin: Style.px(10) - toggle.pad
            toggle_key: ""
            selected: root.toggle_selected
            label: root.no_wifi_reason !== "" ? root.no_wifi_reason : "Wi-Fi"
            checked: root.no_wifi_reason === "" && root.wifi_enabled
            show_state: root.no_wifi_reason === ""
            onToggled: root.toggle_clicked()
        }
    }

    ColumnLayout {
        visible: root.name !== ""
        Layout.fillWidth: true
        spacing: Style.px(4)

        RowLayout {
            Layout.fillWidth: true
            spacing: Style.px(10)

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.px(1)

                Text {
                    text: root.label
                    color: Style.text_muted
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-5)
                    font.letterSpacing: 2
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: root.name
                    color: Style.text_fg
                    font.family: Style.title_font_family
                    font.pixelSize: Style.fs(5)
                }

                Text {
                    visible: root.line !== ""
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.line
                    color: Style.text_muted
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-4)
                }
            }

            Reticle.SignalStair {
                visible: root.strength >= 0
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: Style.px(6)
                implicitHeight: Style.px(16)
                level: Pn.stair_steps(root.strength)
            }

            Text {
                visible: root.strength >= 0
                Layout.alignment: Qt.AlignBottom
                text: Pn.percent_text(root.strength)
                color: Style.text_fg
                font.family: Style.number_font
                font.pixelSize: Style.fs(5)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Style.hairline
        }
    }

    Text {
        visible: root.status_text !== ""
        text: root.status_text
        color: Style.text_muted
        font.family: Style.font_family
        font.pixelSize: Style.fs(-3)
    }
}
