import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.keys

// An outlined button with a key cap and a label: `[ENTER] OPEN`. The edge is the dim ink; hover, focus or `active` (a
// switch that is on, the current tab) turn it to the accent. A style with chip_outline off paints a focused button
// solid instead, as its other action chips do. Without a `key` the cap is left out.
Item {
    id: root

    property string key: ""
    property string label: ""
    // The keyboard cursor is on this button.
    property bool focused: false
    // A latched state, such as Do Not Disturb on or the current tab.
    property bool active: false
    property bool key_enabled: true
    // The most width the button may take; a longer label is elided. 0 means no limit.
    property real max_width: 0
    readonly property bool hovered: area.containsMouse
    readonly property bool lit: root.focused || root.hovered
    readonly property bool solid: root.focused && !Style.chip_outline
    // Inverse-selection styles fill a latched button in the selection color, so its label takes the one inverse ink.
    readonly property bool inverted: root.active && Style.selection_inverse

    signal activated()

    implicitWidth: root.max_width > 0 ? Math.min(row.implicitWidth + Style.px(16), root.max_width) : row.implicitWidth + Style.px(16)
    implicitHeight: Math.round(Style.px(26))
    opacity: root.key_enabled ? 1 : 0.35

    Rectangle {
        anchors.fill: parent
        color: root.solid ? Style.chip_pick : root.active ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.lit || root.active ? (root.solid ? Style.chip_pick : Style.text_accent) : Qt.alpha(Style.text_fg, 0.4)
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        width: Math.min(implicitWidth, root.width - Style.px(16))
        spacing: Style.px(7)

        KeyBadge {
            visible: root.key !== ""
            key: root.key
            on_fill: root.lit || root.active
            font_px: Style.fs(-4)
        }

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: root.label
            color: root.solid ? Style.pal.bg_crust : root.inverted ? Style.selection_fg : root.active && !root.lit ? Style.text_accent : Style.text_fg
            font.family: Style.number_font
            font.pixelSize: Style.fs(-3)
            font.letterSpacing: 1.5
            font.capitalization: Font.AllUppercase
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.key_enabled
        onClicked: root.activated()
    }
}
