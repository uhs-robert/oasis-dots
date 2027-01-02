import QtQuick
import qs.theme
import qs.ui.effects

// The app name set at the top of a toast the way the style's popups set their title (Style.toast_head). Not
// TitleStrip.qml: its close box closes popups, and a toast is dismissed by the card's own ×.
Item {
    id: root

    property string app_name: ""
    property bool critical: false
    // A strip stays inside the card's border; a floating card draws that border and its selection marks further in.
    property bool in_drawer: false
    readonly property bool tab: Style.toast_head === "tab"
    // How far the card pushes its content down to clear this. It follows the title's height, so a larger text size does
    // not run into the content.
    readonly property int room: root.tab ? face.height - 9 : face.height + 2

    Item {
        id: face
        x: root.tab ? 0 : root.in_drawer ? 1 : 3
        y: x
        width: root.tab ? Math.min(root.width, title.implicitWidth + 20) : root.width - x * 2
        height: root.tab ? title.implicitHeight + 6 : Math.max(24, title.implicitHeight + 2)

        Rectangle {
            visible: root.tab
            anchors.fill: parent
            color: root.critical ? Style.pal.error : Style.title_bg
        }

        FadeFill {
            visible: !root.tab
            fill: Style.title_bg
        }

        Rectangle {
            visible: !root.tab
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Style.frame_border_color
        }

        Text {
            id: title
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 20
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.app_name
            color: Style.title_fg
            font.family: Style.title_font_family
            font.pixelSize: Style.fs(-3)
            font.bold: true
            font.capitalization: Font.AllUppercase
            font.letterSpacing: Style.title_spacing
        }
    }
}
