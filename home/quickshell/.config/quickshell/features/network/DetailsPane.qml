pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import qs.features.popups.frames
import "Network.js" as Net

// The header card, the network's facts in a Link and an Addresses column, then its settings.
ColumnLayout {
    id: root

    property var st
    property var target: null
    property string ssid: ""
    property bool loaded: false
    property var profile: null
    property var rows: []
    // 0 to 1.
    property real strength: 0
    property string security: ""
    property string band: ""
    property int setting_selected: 0
    property bool dns_edit_mode: false
    property string dns_text: ""
    property bool saving: false
    property string setting_error: ""
    property var metered_labels: ({})

    signal activate(int i)
    signal dns_edited(string t)
    signal dns_finished(bool apply)

    function focus_dns() {
        dns_input.forceActiveFocus();
    }

    function pick(labels) {
        return labels.map(l => root.rows.find(r => r.label === l)).filter(r => !!r);
    }

    // The header card already shows the SSID, security, signal and band.
    readonly property var link_rows: root.pick(["Channel", "Speed", "BSSID", "MAC", "Profile"])
    readonly property var address_rows: root.pick(["IPv4", "Gateway", "DNS", "IPv6"])
    readonly property var fact_columns: [{ title: "Link", rows: root.link_rows }, { title: "Addresses", rows: root.address_rows }].filter(c => c.rows.length > 0)

    readonly property bool caps: root.st.label_caps || root.st.caps_tracking > 0
    readonly property real row_height: Style.px(24)
    readonly property int column_gap: Math.round(Style.px(20))
    readonly property real label_width: Math.ceil(root.link_rows.concat(root.address_rows).reduce((w, r) => Math.max(w, label_metrics.advanceWidth(r.label)), 0)) + 10
    // Wide fonts cannot hold an address in half the popup, so the columns stack instead. An IPv6 wraps at its colons either way.
    readonly property real widest_value: root.link_rows.concat(root.address_rows).filter(r => r.label !== "IPv6" && r.label !== "Profile")
        .reduce((w, r) => Math.max(w, ...r.value.split("\n").map(v => value_metrics.advanceWidth(v))), 0)
    readonly property bool side_by_side: (root.width - root.column_gap) / 2 >= root.label_width + root.widest_value

    FontMetrics {
        id: label_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
        font.capitalization: root.caps ? Font.AllUppercase : Font.MixedCase
        font.letterSpacing: root.caps ? 1 : 0
    }

    FontMetrics {
        id: value_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
    }

    spacing: Math.round(Style.px(10))

    Text {
        visible: !root.target
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: "Select a network in the list to see its details"
        color: root.st.text_muted
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
    }

    NetHeaderCard {
        visible: !!root.target
        Layout.fillWidth: true
        st: root.st
        state_word: !root.target ? "" : root.target.connected ? "Connected" : root.target.known ? "Saved" : "In range"
        name: root.ssid
        strength: root.strength
        security: root.security
        band: root.band
    }

    GridLayout {
        visible: !!root.target
        Layout.fillWidth: true
        columns: root.side_by_side ? 2 : 1
        columnSpacing: root.column_gap
        rowSpacing: root.spacing

        Repeater {
            model: root.fact_columns

            ColumnLayout {
                id: fact_column
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: Math.round(Style.px(5))

                MenuSection {
                    Layout.fillWidth: true
                    label: fact_column.modelData.title
                }

                Repeater {
                    model: fact_column.modelData.rows

                    Item {
                        id: fact
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: Math.max(fact_label.implicitHeight, fact_value.implicitHeight)

                        Text {
                            id: fact_label
                            // On the value's first baseline, whatever the two fonts are.
                            y: fact_value.baselineOffset - baselineOffset
                            text: fact.modelData.label
                            color: root.st.text_muted
                            font: label_metrics.font
                        }

                        Text {
                            id: fact_value
                            x: root.label_width
                            width: Math.max(0, fact.width - x)
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            text: fact.modelData.label === "IPv6" ? Net.breakable_address(fact.modelData.value) : fact.modelData.value
                            lineHeight: lineCount > 1 ? root.st.wrap_leading : 1
                            color: root.st.text_fg
                            font: value_metrics.font
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        visible: !!root.target
        Layout.fillWidth: true
        spacing: Math.round(Style.px(4))

        MenuSection {
            Layout.fillWidth: true
            label: "Settings"
        }

        Text {
            visible: !root.profile
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: !root.target || !root.target.known ? "Connect to edit settings" : root.loaded ? "No saved profile found" : "Loading…"
            color: root.st.text_muted
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-2)
        }

        ToggleRow {
            visible: !!root.profile
            min_height: root.row_height
            label: "Autoconnect"
            toggle_key: ""
            checked: !!root.profile && root.profile.autoconnect
            selected: root.setting_selected === 0
            onToggled: root.activate(0)
        }

        ToggleRow {
            visible: !!root.profile
            min_height: root.row_height
            label: "Metered"
            toggle_key: ""
            checked: !!root.profile && root.profile.metered === "yes"
            state_label: root.profile ? root.metered_labels[root.profile.metered] || "Auto" : ""
            selected: root.setting_selected === 1
            onToggled: root.activate(1)
        }

        MenuRow {
            id: dns_row
            readonly property real pad: 6
            visible: !!root.profile && !root.dns_edit_mode
            Layout.fillWidth: true
            implicitHeight: Math.max(root.row_height, dns_value.implicitHeight + 6)
            selected: root.setting_selected === 2

            Text {
                id: dns_label
                x: dns_row.pad + dns_row.inset
                anchors.verticalCenter: parent.verticalCenter
                text: "DNS"
                color: dns_row.fg(root.st.text_strong)
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-1)
            }

            // One line while connected, so the three rows stand alike: the Addresses column lists the servers too. With
            // no such column this is the only place they show, so it wraps.
            Text {
                id: dns_value
                readonly property bool wraps: !!root.target && !root.target.connected
                x: dns_label.x + dns_label.implicitWidth + 12
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, dns_row.width - x - dns_row.pad - dns_row.key_space)
                horizontalAlignment: Text.AlignRight
                wrapMode: wraps ? Text.Wrap : Text.NoWrap
                elide: wraps ? Text.ElideNone : Text.ElideRight
                lineHeight: lineCount > 1 ? root.st.wrap_leading : 1
                text: root.profile && root.profile.dns.length > 0 ? root.profile.dns.join("  ") : "Auto"
                color: dns_row.fg(root.profile && root.profile.dns.length > 0 ? root.st.text_fg : root.st.toggle_off)
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.activate(2)
            }
        }
    }

    ColumnLayout {
        visible: root.dns_edit_mode
        Layout.fillWidth: true
        spacing: 6

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: "DNS for " + root.ssid
            color: root.st.text_strong
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-1)
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Style.px(26)
            radius: Style.radius(4)
            color: Style.pal.bg_surface

            TextInput {
                id: dns_input
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                color: root.st.text_fg
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-1)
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
            color: root.st.text_muted
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-3)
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
        color: root.st.text_muted
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
    }

    Text {
        visible: root.setting_error !== ""
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.setting_error
        color: Style.pal.warning
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
    }
}
