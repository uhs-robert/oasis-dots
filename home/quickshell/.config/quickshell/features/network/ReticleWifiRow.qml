import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import qs.ui.menu
import qs.theme
import qs.styles.reticle.widgets as Reticle
import "ReticleNetwork.js" as Pn

// A network in Reticle's list: the signal stair, the name, the percent, a lock for a secured network and a star for a
// saved one. The selected row is boxed by MenuRow. The "Advanced..." row has the name alone.
MenuRow {
    id: root

    required property var modelData
    required property int index

    readonly property bool is_advanced: !!root.modelData.advanced
    readonly property real strength: root.modelData.signalStrength || 0

    signal activated()

    height: Style.px(34)

    Rectangle {
        visible: !root.selected
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Style.hairline_dim
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.px(10) + root.inset
        anchors.rightMargin: Style.px(10)
        spacing: Style.px(10)

        Reticle.SignalStair {
            visible: !root.is_advanced
            implicitHeight: Style.px(13)
            level: Pn.stair_steps(root.strength)
            lit: root.fg(root.modelData.connected ? Style.text_accent : Style.text_fg)
            dim: root.fg(Style.text_dim)
        }

        RowLabel {
            Layout.fillWidth: true
            Layout.leftMargin: root.is_advanced ? Style.px(32) : 0
            elide: Text.ElideRight
            label: root.is_advanced ? "Advanced…" : root.modelData.name
            color: root.fg(root.is_advanced ? Style.text_muted : root.modelData.connected ? Style.text_accent : Style.text_fg)
            font.family: Style.font_family
            font.pixelSize: Style.fs(-1)
        }

        Text {
            visible: !root.is_advanced
            text: Pn.percent_text(root.strength)
            color: root.fg(Style.text_muted)
            font.family: Style.number_font
            font.pixelSize: Style.fs(-3)
        }

        // Fixed-width cells keep the percent column aligned when a row has no lock or star.
        Text {
            visible: !root.is_advanced
            Layout.preferredWidth: Style.px(14)
            horizontalAlignment: Text.AlignHCenter
            text: root.modelData.security !== WifiSecurityType.Open ? "" : ""
            color: root.fg(Style.text_muted)
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }

        Text {
            visible: !root.is_advanced
            Layout.preferredWidth: Style.px(14)
            horizontalAlignment: Text.AlignHCenter
            text: root.modelData.known ? "" : ""
            color: root.fg(Style.text_muted)
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.activated()
    }
}
