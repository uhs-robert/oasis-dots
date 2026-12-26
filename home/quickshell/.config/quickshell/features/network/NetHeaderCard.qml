pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.grid
import qs.styles.goldeneye.widgets as Goldeneye
import qs.styles.ps2.widgets as Ps2

// The network a Details or join view is about. The goldeneye watch draws its signal dial in the card's place.
Item {
    id: root

    property var st: Style.for_item(root)
    property string state_word: ""
    property string name: ""
    // 0 to 1.
    property real strength: 0
    // Either may be empty: the band is known only once the details are fetched.
    property string security: ""
    property string band: ""

    readonly property bool watch: root.st.link_style === "watch"
    readonly property bool ps2: root.st.console_views === "ps2"
    readonly property int pad: Math.round(Style.px(10))

    implicitHeight: root.watch ? watch_header.implicitHeight + 4 : card_column.implicitHeight + (root.pad + tile.ring) * 2

    component Tag: Rectangle {
        id: tag
        property string text: ""
        visible: tag.text !== ""
        implicitWidth: tag_text.implicitWidth + Math.round(Style.px(12))
        implicitHeight: tag_text.implicitHeight + Math.round(Style.px(4))
        radius: Style.radius(3)
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(root.st.text_muted, 0.6)

        Text {
            id: tag_text
            anchors.centerIn: parent
            text: tag.text
            color: root.st.text_fg
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-4)
            font.capitalization: root.st.label_caps ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: root.st.label_caps ? 1 : 0
        }
    }

    Goldeneye.GaugeHeader {
        id: watch_header
        visible: root.watch
        anchors.left: parent.left
        anchors.right: parent.right
        size: Style.px(100)
        value: root.strength
        label: "SIGNAL"

        Goldeneye.ReadoutLine {
            Layout.fillWidth: true
            label: root.state_word === "Connected" ? "LINK SECURE" : root.state_word.toUpperCase()
            text: root.name
        }

        RowLayout {
            Layout.fillWidth: true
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

            Item { Layout.fillWidth: true }
        }
    }

    GridTile {
        id: tile
        visible: !root.watch
        anchors.fill: parent
        kind: "detail"
        line_color: Style.hairline.a > 0 ? Style.hairline : Qt.alpha(Style.frame_border_color, 0.7)
    }

    ColumnLayout {
        id: card_column
        visible: !root.watch
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.pad + tile.ring
        spacing: Math.round(Style.px(6))

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(Style.px(12))

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1

                Text {
                    text: root.state_word
                    color: root.state_word === "Connected" ? root.st.text_accent : root.st.text_muted
                    font.family: root.st.label_font_family
                    font.pixelSize: root.st.fs(-4)
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.5
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: root.name
                    color: root.st.text_strong
                    font.family: root.st.title_font_family
                    font.pixelSize: root.st.fs(3)
                }
            }

            SignalSteps {
                visible: !root.ps2
                Layout.alignment: Qt.AlignVCenter
                st: root.st
                size: Math.round(Style.px(20))
                strength: root.strength
            }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: Math.round(root.strength * 100) + "%"
                color: root.st.text_strong
                font.family: root.st.number_font
                font.pixelSize: root.st.fs(5)
                font.weight: root.ps2 ? Font.Light : Font.Normal
            }
        }

        // PS2 reads signal on its System Configuration glow bar.
        Loader {
            active: root.ps2
            visible: active
            Layout.fillWidth: true
            sourceComponent: Ps2.GlowBar {
                value: root.strength
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(Style.px(6))

            Tag { text: root.security }
            Tag { text: root.band }
            Item { Layout.fillWidth: true }
        }
    }
}
