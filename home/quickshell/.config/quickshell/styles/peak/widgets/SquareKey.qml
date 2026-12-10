import QtQuick
import qs.theme

// A square transport key: an outlined box around a glyph, accent-tinted while its mode is on, boxed heavier when it is
// the main key, dimmed when it cannot act. A badge (the loop key's "1") sits in the corner.
Item {
    id: root

    property string icon: ""
    property string badge: ""
    property bool main: false
    property bool active: false
    property bool key_enabled: true

    signal activated()

    implicitWidth: Math.round(Style.px(root.main ? 46 : 38))
    implicitHeight: root.implicitWidth
    opacity: root.key_enabled ? 1 : 0.35

    // Inverse-selection styles paint the filled key's glyph in one color, as CardSlot does, because their fill matches
    // the text and accent colors.
    readonly property bool inverted: (root.main || root.active) && Style.selection_inverse

    Rectangle {
        anchors.fill: parent
        color: root.active || root.main ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.active ? Style.text_accent : root.main ? Style.text_fg : area.containsMouse ? Style.text_fg : Qt.alpha(Style.text_fg, 0.4)
    }

    Text {
        anchors.centerIn: parent
        text: root.icon
        color: root.inverted ? Style.selection_fg : root.active ? Style.text_accent : Style.text_fg
        font.family: Style.font_family
        font.pixelSize: Math.round(root.width * 0.42)
    }

    Text {
        visible: root.badge !== ""
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 3
        anchors.bottomMargin: 1
        text: root.badge
        color: root.inverted ? Style.selection_fg : Style.text_accent
        font.family: Style.number_font
        font.pixelSize: Style.fs(-4)
        font.bold: true
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.key_enabled
        onClicked: root.activated()
    }
}
