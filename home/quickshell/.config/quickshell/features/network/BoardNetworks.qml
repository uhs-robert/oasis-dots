pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import qs.theme
import qs.ui.frames
import qs.ui.menu
import qs.styles.goldeneye.widgets as Goldeneye
import "../../styles/goldeneye/Watch.js" as W
import "BoardRows.js" as Rows

// GoldenEye's network board: a tally of the link, its signal and the saved and in-range counts, every network as one
// table line under its state's heading, and the picked line in full below.
ColumnLayout {
    id: root

    property var st: Style
    // The popup's cursor rows: the networks in Rows.order, then "Advanced…".
    property var rows: []
    // -1 is the Wi-Fi switch.
    property int selected: 0
    // The linked Wi-Fi network, null without one.
    property var wifi: null
    property string wifi_name: ""
    property string wifi_ipv4: ""
    // Empty without a linked cable.
    property string wired_name: ""
    property string wired_ipv4: ""
    // Of the Wi-Fi link, or of the cable when it is the only link.
    property string speed: ""
    property string link_state: ""
    property bool scanning: false
    property bool wifi_enabled: false
    property string no_wifi_reason: ""
    // A connect that failed, { name, reason }, null without one.
    property var failure: null
    // The network the forget prompt asks about, "" without a prompt.
    property string forget_name: ""
    property real max_list_height: 0

    signal toggle_clicked()
    signal row_clicked(int index)

    // Headings are as tall as rows, so every scroll position lands on a whole line.
    readonly property real line_h: Style.px(22)
    readonly property var lines: Rows.lines(root.rows)
    readonly property var networks: root.rows.filter(r => !r.advanced)
    readonly property var counts: Rows.counts(root.networks)
    readonly property var picked: root.rows[root.selected] || null
    readonly property bool down: root.link_state === "NO UPLINK"
    readonly property var state_colors: ({ linked: Style.text_accent, saved: Style.pal.bright_green, range: Style.pal.info, hand: Style.wk.soft })

    function security_word(security) {
        switch (security) {
        case WifiSecurityType.Open: return "OPEN";
        case WifiSecurityType.Sae:
        case WifiSecurityType.Wpa3SuiteB192: return "WPA3";
        case WifiSecurityType.Wpa2Psk:
        case WifiSecurityType.Wpa2Eap: return "WPA2";
        case WifiSecurityType.WpaPsk:
        case WifiSecurityType.WpaEap: return "WPA";
        case WifiSecurityType.StaticWep:
        case WifiSecurityType.DynamicWep: return "WEP";
        case WifiSecurityType.Leap: return "LEAP";
        case WifiSecurityType.Owe: return "OWE";
        }
        return "????";
    }

    spacing: Style.px(6)

    onSelectedChanged: board.reveal(root.selected)
    // A refresh can move the picked line without changing its index.
    onLinesChanged: Qt.callLater(() => board.reveal(root.selected))

    component MonoText: Text {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: W.mono_font
        font.pixelSize: root.st.fs(-4)
    }

    // The widest security word and percent, so their columns line up across rows.
    TextMetrics {
        id: security_width
        text: "WPA3"
        font.family: W.mono_font
        font.pixelSize: root.st.fs(-4)
    }

    TextMetrics {
        id: percent_width
        text: "100%"
        font.family: W.mono_font
        font.pixelSize: root.st.fs(-3)
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(Style.px(64), link_column.implicitHeight + Style.px(16))
        spacing: 6

        // A Layout sizes these Items, not their frames: a Shape takes its implicit size from its own path.
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Goldeneye.CutFrame {
                anchors.fill: parent
                line: root.down ? Style.pal.error : Qt.alpha(Style.wk.mid, 0.4)
                fill: root.down ? Qt.alpha(Style.pal.error, 0.12) : "transparent"
            }

            ColumnLayout {
                id: link_column
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.px(12)
                anchors.rightMargin: Style.px(12)
                spacing: 3

                Text {
                    text: root.link_state
                    color: root.down ? Style.pal.error : Style.wk.soft
                    font.family: W.head_font
                    font.pixelSize: root.st.fs(-6)
                    font.letterSpacing: 2
                }

                MonoText {
                    Layout.fillWidth: true
                    text: root.wifi ? root.wifi.name.toUpperCase() : root.wired_name !== "" ? "WIRED " + root.wired_name.toUpperCase() : "NOT LINKED"
                    color: root.wifi || root.wired_name !== "" ? Style.wk.lit : Style.wk.dim
                    font.pixelSize: root.st.fs(0)
                }

                MonoText {
                    Layout.fillWidth: true
                    text: {
                        if (!root.wifi && root.wired_name === "") return "--";
                        const address = root.wifi ? root.wifi_ipv4 : root.wired_ipv4;
                        return [address, root.speed].filter(v => v !== "").join(" · ") || "NO ADDRESS";
                    }
                    color: Style.wk.mid
                    font.pixelSize: root.st.fs(-3)
                }

                MonoText {
                    Layout.fillWidth: true
                    visible: !!root.wifi && root.wired_name !== ""
                    text: ["WIRED " + root.wired_name.toUpperCase(), root.wired_ipv4].filter(v => v !== "").join(" · ")
                    color: Style.wk.soft
                    font.pixelSize: root.st.fs(-3)
                }
            }
        }

        Item {
            Layout.preferredWidth: Style.px(104)
            Layout.fillHeight: true

            Goldeneye.TallyCell {
                anchors.fill: parent
                st: root.st
                digits: root.wifi ? String(Rows.percent(root.wifi.signalStrength)).padStart(2, "0") : "--"
                label: "SIGNAL %"
                tone: root.wifi ? Style.wk.lit : Style.wk.dim
                meter: Component {
                    Goldeneye.PlateMeter {
                        implicitWidth: Style.px(76)
                        implicitHeight: Style.px(7)
                        spacing: 2
                        slant: 0.4
                        notched: false
                        value: root.wifi ? root.wifi.signalStrength : 0
                    }
                }
            }
        }

        Item {
            Layout.preferredWidth: Style.px(78)
            Layout.fillHeight: true

            Goldeneye.TallyCell {
                anchors.fill: parent
                st: root.st
                count: root.counts.saved
                label: "SAVED"
                tone: root.counts.saved > 0 ? Style.pal.bright_green : Style.wk.dim
            }
        }

        Item {
            Layout.preferredWidth: Style.px(78)
            Layout.fillHeight: true

            Goldeneye.TallyCell {
                anchors.fill: parent
                st: root.st
                count: root.counts.range
                label: "IN RANGE"
                tone: root.counts.range > 0 ? Style.pal.info : Style.wk.dim
            }
        }
    }

    ToggleRow {
        label: root.no_wifi_reason !== "" ? root.no_wifi_reason.toUpperCase() : ["UPLINK", root.wifi_name.toUpperCase()].filter(v => v !== "").join(" · ")
        checked: root.no_wifi_reason === "" && root.wifi_enabled
        show_state: root.no_wifi_reason === ""
        selected: root.selected === -1
        onToggled: root.toggle_clicked()
    }

    Goldeneye.BoardList {
        id: board
        Layout.fillWidth: true
        Layout.preferredHeight: root.line_h * Math.min(root.lines.length, Math.floor(root.max_list_height / root.line_h))
        lines: root.lines
        line_h: root.line_h

        delegate: Item {
            id: line
            required property var modelData
            readonly property bool is_head: line.modelData.head
            readonly property bool stranded: line.is_head && board.stranded(line.y)
            readonly property color state_color: root.state_colors[line.modelData.state]
            readonly property var row: line.is_head ? null : root.rows[line.modelData.index] || null

            width: board.line_width
            height: root.line_h

            Goldeneye.BoardHeading {
                visible: line.is_head && !line.stranded
                anchors.fill: parent
                anchors.leftMargin: 2
                anchors.rightMargin: 2
                anchors.topMargin: 2
                st: root.st
                word: line.is_head ? Rows.words[line.modelData.state] : ""
                note: line.modelData.state === "hand" && root.networks.length === 0 ? Rows.empty_reason(root.no_wifi_reason, root.wifi_enabled) : ""
                tone: line.state_color
            }

            Loader {
                anchors.fill: parent
                active: !!line.row
                sourceComponent: Rectangle {
                    id: entry
                    readonly property bool advanced: !!line.row.advanced
                    readonly property bool picked: line.modelData.index === root.selected

                    color: entry.picked ? Style.selection_bg : "transparent"

                    CornerBrackets {
                        anchors.fill: parent
                        visible: entry.picked
                        color: Style.text_accent
                        all_corners: true
                        inset: 0
                        arm: 5
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        MonoText {
                            text: entry.advanced ? ">>" : String(line.modelData.index + 1).padStart(2, "0")
                            color: Style.wk.dim
                        }

                        MonoText {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: entry.advanced ? "ADVANCED…" : line.row.name.toUpperCase()
                            color: entry.advanced ? Style.wk.mid : line.row.connected ? Style.text_accent : Style.wk.lit
                            font.pixelSize: root.st.fs(-1)
                        }

                        Text {
                            visible: !entry.advanced && line.row.security !== WifiSecurityType.Open
                            text: "\uf023"
                            color: Style.wk.mid
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                        }

                        MonoText {
                            visible: !entry.advanced
                            Layout.preferredWidth: security_width.advanceWidth
                            elide: Text.ElideNone
                            text: entry.advanced ? "" : root.security_word(line.row.security)
                            color: !entry.advanced && line.row.security === WifiSecurityType.Open ? Style.wk.dim : Style.wk.soft
                        }

                        Goldeneye.PlateMeter {
                            visible: !entry.advanced
                            Layout.preferredWidth: Style.px(74)
                            Layout.preferredHeight: Style.px(8)
                            spacing: 2
                            slant: 0.4
                            notched: false
                            value: entry.advanced ? 0 : line.row.signalStrength
                        }

                        MonoText {
                            visible: !entry.advanced
                            Layout.preferredWidth: percent_width.advanceWidth
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideNone
                            text: entry.advanced ? "" : Rows.percent(line.row.signalStrength) + "%"
                            color: Style.wk.mid
                            font.pixelSize: root.st.fs(-3)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.row_clicked(line.modelData.index)
                    }
                }
            }
        }

        Goldeneye.ScanStatic {
            anchors.fill: parent
            z: 10
            scanning: root.scanning
        }
    }

    // The picked line in full, or the forget prompt, or why a connect failed.
    Item {
        id: strip
        readonly property bool forgetting: root.forget_name !== ""
        readonly property var net: root.picked && !root.picked.advanced ? root.picked : null
        // The failed network heads the strip even if the cursor had already moved on.
        readonly property bool failed: !strip.forgetting && !!root.failure
        readonly property bool alarmed: strip.forgetting || strip.failed

        Layout.fillWidth: true
        implicitHeight: Style.px(52)

        Goldeneye.CutFrame {
            anchors.fill: parent
            line: strip.alarmed ? Style.pal.error : Qt.alpha(Style.wk.mid, 0.45)
            fill: strip.alarmed ? Qt.alpha(Style.pal.error, 0.12) : "transparent"
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.px(12)
            anchors.rightMargin: Style.px(12)
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            spacing: 2

            MonoText {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                text: strip.forgetting ? "FORGET " + root.forget_name.toUpperCase() + "?"
                    : strip.failed ? root.failure.name.toUpperCase()
                    : strip.net ? strip.net.name.toUpperCase() : root.picked ? "ADVANCED…" : "UPLINK RADIO"
                color: strip.forgetting ? Style.pal.error : Style.wk.lit
                font.pixelSize: root.st.fs(-2)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                MonoText {
                    Layout.fillWidth: true
                    text: {
                        if (strip.forgetting) return "Y FORGETS · N KEEPS";
                        if (strip.failed) return root.failure.reason.toUpperCase();
                        const net = strip.net;
                        if (net) {
                            const parts = [Rows.words[Rows.state_of(net)], root.security_word(net.security), Rows.enter_word(net, net.security === WifiSecurityType.Open)];
                            if (net.known) parts.push("X FORGETS");
                            return parts.join(" · ");
                        }
                        if (root.picked) return Rows.enter_word(root.picked, false);
                        if (root.no_wifi_reason !== "") return root.no_wifi_reason.toUpperCase();
                        return "T OR ENTER SWITCHES IT " + (root.wifi_enabled ? "OFF" : "ON");
                    }
                    color: strip.alarmed ? Style.pal.error : Style.wk.soft
                }

                MonoText {
                    visible: !!strip.net && !strip.alarmed
                    text: strip.net ? "SIGNAL " + Rows.percent(strip.net.signalStrength) + "%" : ""
                    color: Style.wk.mid
                }
            }
        }
    }
}
