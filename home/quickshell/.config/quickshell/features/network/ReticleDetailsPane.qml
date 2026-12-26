import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import qs.features.popups.frames
import "ReticleNetwork.js" as Pn

// Reticle's Details screen: the network's large header, its facts in two columns (its own on the left, its address on
// the right) and the Autoconnect, Metered and DNS rows full width below. Inputs and signals are those of
// DetailsPane.qml, so NetworkPopup drives either one.
ColumnLayout {
    id: root

    property var target: null
    property string ssid: ""
    property bool loaded: false
    property var profile: null
    property var rows: []
    property int setting_selected: 0
    property bool dns_edit_mode: false
    property string dns_text: ""
    property bool saving: false
    property string setting_error: ""
    property var metered_labels: ({})

    // The Signal row is the scan's reading; the scan row's own strength is the fallback before the details arrive.
    readonly property real signal_strength: {
        if (!root.target) return -1;
        const row = root.rows.find(r => r.label === "Signal");
        const pct = row ? parseInt(row.value) : NaN;
        return isNaN(pct) ? root.target.signalStrength : pct / 100;
    }
    readonly property var columns: Pn.split_details(root.rows)

    signal activate(int i)
    signal dns_edited(string t)
    signal dns_finished(bool apply)

    function focus_dns() {
        dns_input.forceActiveFocus();
    }

    spacing: Style.px(8)

    ReticleWifiHeader {
        Layout.fillWidth: true
        label: "DETAILS"
        name: root.target ? root.ssid : ""
        strength: root.signal_strength
    }

    Text {
        visible: !root.target
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: "Select a network in the list to see its details"
        color: Style.text_muted
        font.family: Style.font_family
        font.pixelSize: Style.fs(-2)
    }

    RowLayout {
        visible: !!root.target
        Layout.fillWidth: true
        spacing: Style.px(20)

        Repeater {
            model: [root.columns.left, root.columns.right]

            ColumnLayout {
                id: detail_column
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 0

                Repeater {
                    model: detail_column.modelData

                    Item {
                        id: detail_row
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: Math.max(detail_label.implicitHeight, detail_value.implicitHeight) + Style.px(10)

                        Text {
                            id: detail_label
                            y: Style.px(5)
                            width: Style.px(64)
                            text: detail_row.modelData.label.toUpperCase()
                            color: Style.text_muted
                            font.family: Style.number_font
                            font.pixelSize: Style.fs(-5)
                            font.letterSpacing: 2
                        }

                        Text {
                            id: detail_value
                            x: Style.px(70)
                            y: Style.px(5)
                            width: Math.max(0, detail_row.width - x)
                            wrapMode: Text.WrapAnywhere
                            textFormat: Text.PlainText
                            text: detail_row.modelData.value
                            color: Style.text_fg
                            font.family: Style.font_family
                            font.pixelSize: Style.fs(-2)
                        }

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 1
                            color: Style.hairline_dim
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: !!root.target && !root.profile
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: !root.target || !root.target.known ? "Connect to edit settings" : root.loaded ? "No saved profile found" : "Loading…"
        color: Style.text_muted
        font.family: Style.font_family
        font.pixelSize: Style.fs(-2)
    }

    // One boxed settings row; the box takes the accent edge while selected.
    component SettingBox: Rectangle {
        property bool selected: false
        readonly property bool inverted: selected && Style.selection_inverse
        Layout.fillWidth: true
        color: selected ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: selected ? Style.text_accent : Style.hairline
    }

    SettingBox {
        visible: !!root.profile
        selected: root.setting_selected === 0
        implicitHeight: autoconnect.implicitHeight + Style.px(14)

        ToggleRow {
            id: autoconnect
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.px(10)
            anchors.rightMargin: Style.px(10)
            label: "Autoconnect"
            toggle_key: ""
            selected: root.setting_selected === 0
            checked: !!root.profile && root.profile.autoconnect
            onToggled: root.activate(0)
        }
    }

    SettingBox {
        visible: !!root.profile
        selected: root.setting_selected === 1
        implicitHeight: metered.implicitHeight + Style.px(14)

        ToggleRow {
            id: metered
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.px(10)
            anchors.rightMargin: Style.px(10)
            label: "Metered"
            toggle_key: ""
            selected: root.setting_selected === 1
            checked: !!root.profile && root.profile.metered === "yes"
            state_label: root.profile ? root.metered_labels[root.profile.metered] || "Auto" : ""
            onToggled: root.activate(1)
        }
    }

    SettingBox {
        visible: !!root.profile && !root.dns_edit_mode
        selected: root.setting_selected === 2
        implicitHeight: Math.max(dns_label.implicitHeight, dns_value.implicitHeight) + Style.px(16)

        Text {
            id: dns_label
            x: Style.px(10) + autoconnect.pad + autoconnect.inset
            anchors.verticalCenter: parent.verticalCenter
            text: "DNS"
            color: parent.inverted ? Style.selection_fg : Style.text_strong
            font.family: Style.font_family
            font.pixelSize: Style.fs(-1)
        }

        Text {
            id: dns_value
            x: dns_label.x + dns_label.implicitWidth + Style.px(12)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - x - Style.px(10) - autoconnect.pad)
            horizontalAlignment: Text.AlignRight
            wrapMode: Text.Wrap
            text: root.profile && root.profile.dns.length > 0 ? root.profile.dns.join(" ") : "Auto"
            color: parent.inverted ? Style.selection_fg : root.profile && root.profile.dns.length > 0 ? Style.text_fg : Style.toggle_off
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.activate(2)
        }
    }

    ColumnLayout {
        visible: root.dns_edit_mode
        Layout.fillWidth: true
        spacing: Style.px(6)

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: "DNS for " + root.ssid
            color: Style.text_strong
            font.family: Style.font_family
            font.pixelSize: Style.fs(-1)
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Style.px(30)
            color: Style.pal.bg_surface
            border.width: 1
            border.color: Style.text_accent

            TextInput {
                id: dns_input
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                color: Style.text_fg
                font.family: Style.font_family
                font.pixelSize: Style.fs(-1)
                text: root.dns_text
                onTextChanged: root.dns_edited(text)

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.dns_finished(true);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        root.dns_finished(false);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        event.accepted = true;
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "Separate with spaces; leave blank for automatic"
            color: Style.text_muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-3)
        }

        MenuFooter {
            Layout.fillWidth: true
            wrap: true
            text: "Enter apply · Esc cancel"
        }
    }

    Text {
        visible: root.saving
        text: root.profile && root.profile.active ? "Applying…" : "Saving…"
        color: Style.text_muted
        font.family: Style.font_family
        font.pixelSize: Style.fs(-3)
    }

    Text {
        visible: root.setting_error !== ""
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.setting_error
        color: Style.pal.warning
        font.family: Style.font_family
        font.pixelSize: Style.fs(-3)
    }
}
