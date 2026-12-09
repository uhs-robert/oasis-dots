import QtQuick
import qs.theme
import qs.features.popups
import qs.ui.frames

// A VGUI window title strip: tracked caps on a tinted band over a hairline, with a close box at the right.
// A style with title_index numbers the title and a title_readout fills the right end when no live value does.
Item {
    id: root

    property var st: Style.for_item(root)
    property string title: ""
    property string readout_value: ""
    property bool closable: true
    // The style's static title_readout, for a caller that does not draw it itself.
    property bool show_readout: false
    // Dropped for a popup with no name in the style's title_index.
    property string popup_name: ""
    // Overrides the title colour when set, e.g. with the active submap's.
    property color title_color: "transparent"

    implicitHeight: Math.max(24, title_text.implicitHeight + 10)
    // The narrowest width that shows the whole title; mirrors title_text's width limit.
    readonly property bool has_close: root.closable && root.st.title_close
    readonly property string right_text: root.readout_value !== "" || !root.show_readout ? root.readout_value : root.st.title_readout.replace("{code}", root.title.slice(0, 3))
    readonly property real min_width: title_text.x + title_text.implicitWidth + 8 + (root.has_close ? 22 : 8) + (value_text.visible ? value_text.implicitWidth + 8 : 0)

    Rectangle {
        anchors.fill: parent
        color: root.st.title_strip
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: root.st.hairline.a > 0 ? root.st.hairline : root.st.frame_border_color
    }

    TitleIndex {
        id: title_index
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        st: root.st
        name: root.popup_name
        size: root.st.fs(-3)
    }

    Text {
        id: title_text
        x: 12 + title_index.space
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, Math.min(implicitWidth, (value_text.visible ? value_text.x : root.has_close ? close_box.x : root.width) - x - 8))
        elide: Text.ElideRight
        text: root.title
        color: root.title_color.a > 0 ? root.title_color : root.st.title_fg
        font.family: root.st.title_font_family
        font.pixelSize: root.st.fs(-3)
        font.bold: true
        font.capitalization: Font.AllUppercase
        font.letterSpacing: root.st.title_spacing
    }

    Text {
        id: value_text
        visible: root.right_text !== ""
        anchors.right: close_box.visible ? close_box.left : parent.right
        anchors.rightMargin: close_box.visible ? 8 : 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.right_text
        color: root.st.text_muted
        font.family: root.st.number_font
        font.pixelSize: root.st.fs(-4)
        font.bold: true
    }

    Rectangle {
        id: close_box
        visible: root.has_close
        anchors.right: parent.right
        anchors.rightMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        width: 15
        height: 15
        color: close_area.containsMouse ? root.st.title_strip : "transparent"
        border.width: 1
        border.color: root.st.hairline_dim.a > 0 ? root.st.hairline_dim : root.st.frame_border_color

        Text {
            anchors.centerIn: parent
            text: "×"
            color: root.st.text_muted
            font.family: root.st.number_font
            font.pixelSize: 11
            font.bold: true
        }

        MouseArea {
            id: close_area
            anchors.fill: parent
            anchors.margins: -3
            hoverEnabled: true
            onClicked: Popups.close()
        }
    }
}
