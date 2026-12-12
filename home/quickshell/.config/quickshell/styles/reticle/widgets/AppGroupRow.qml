import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.theme

// One app in the Reticle notification center: its icon, name and a count box, with a marker for open or closed. The count
// box is outlined in the accent while the app holds unread notifications and in the error color when one of them is
// critical. Selected draws the accent outline and tint.
Item {
    id: root

    property string icon: ""
    property string name: ""
    property int count: 0
    property int unread: 0
    property bool critical: false
    property bool expanded: false
    property bool selected: false
    // Inverse-selection styles repaint a selected row's text in one color, as CardSlot does.
    readonly property bool inverted: root.selected && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : Style.text_fg
    readonly property color box_color: root.inverted ? Style.selection_fg : root.critical ? Style.pal.error : root.unread > 0 ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)

    signal clicked()

    implicitHeight: Math.round(Style.px(34))

    Rectangle {
        anchors.fill: parent
        color: root.selected ? Style.selection_bg : "transparent"
        border.width: root.selected && Style.selection_solid ? 1 : 0
        border.color: Style.selection_border
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.px(10)
        anchors.rightMargin: Style.px(10)
        spacing: Style.px(12)

        Item {
            Layout.preferredWidth: Style.px(18)
            Layout.preferredHeight: Style.px(18)

            Image {
                id: app_icon
                anchors.fill: parent
                visible: root.icon !== "" && status === Image.Ready
                source: root.icon !== "" ? Quickshell.iconPath(root.icon, true) : ""
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                fillMode: Image.PreserveAspectFit
            }

            Text {
                anchors.centerIn: parent
                visible: !app_icon.visible
                text: "\u{f009a}"
                color: root.inverted ? Style.selection_fg : Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(1)
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: root.name
            color: root.ink
            font.family: Style.font_family
            font.pixelSize: Style.fs(0)
        }

        Rectangle {
            implicitWidth: Math.max(implicitHeight, count_label.implicitWidth + Style.px(12))
            implicitHeight: count_label.implicitHeight + Style.px(6)
            color: "transparent"
            border.width: 1
            border.color: root.box_color

            Text {
                id: count_label
                anchors.centerIn: parent
                text: root.count
                color: root.box_color
                font.family: Style.number_font
                font.pixelSize: Style.fs(-3)
            }
        }

        Text {
            text: root.expanded ? "▾" : "▸"
            color: root.inverted ? Style.selection_fg : Style.text_muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-3)
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
