import QtQuick
import QtQuick.Layouts
import qs.ui.effects
import qs.theme
import "../../ui/keys/KeyHints.js" as KeyHints

// A notifications header button (icon, label, key cap), drawn like a notification card's action chip.
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property string key_hint: ""
    property bool active: false

    // The card chip's picked fill. An outline style's chip_pick is too faint to fill with, and the card's hand would read
    // as a cursor on a latched button.
    readonly property color latched_fill: Style.chip_outline ? Style.text_accent : Style.chip_pick
    readonly property color ink: root.active ? Style.pal.bg_crust : Style.chip_fg.a > 0 ? Style.chip_fg : Style.pal.secondary

    signal activated()

    implicitWidth: row.implicitWidth + 28
    implicitHeight: row.implicitHeight + 16
    radius: Style.pill_chips ? height / 2 : Style.radius(13)
    color: root.active ? root.latched_fill : Style.boxed_cards ? "transparent" : Style.card_layout === "tile" ? Style.tab_active_bg : Style.pal.bg_surface
    border.width: Style.boxed_cards || root.active || mouse_area.containsMouse ? 1 : 0
    border.color: root.active ? root.latched_fill : mouse_area.containsMouse ? Style.text_accent : Style.chip_border.a > 0 ? Style.chip_border : Style.key_border

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Text {
            text: root.icon
            color: root.ink
            font.family: Style.font_family
            font.pixelSize: Style.font_size
        }

        Text {
            text: root.label
            color: root.ink
            font.bold: root.active
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
            font.capitalization: Style.tab_caps || Style.caps_tracking > 0 ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: Style.caps_tracking > 0 ? Style.caps_tracking * 0.7 : Style.tab_caps ? Style.label_spacing * 0.6 : 0
        }

        Rectangle {
            id: key_cap
            visible: root.key_hint !== ""
            readonly property bool orb: Style.materia.key !== undefined
            readonly property bool pixel_ring: Style.pixel_border.a > 0
            readonly property int ring_width: KeyHints.cap_ring_width(Style)
            implicitWidth: key_cap.orb ? Math.max(16, key_label.implicitWidth + 8) : key_label.implicitWidth + 6 + key_cap.ring_width * 2
            // Other styles keep the fixed 16px cap; a pixel ring's 16px text needs more.
            implicitHeight: key_cap.pixel_ring ? Math.max(16, key_label.implicitHeight + key_cap.ring_width * 2) : 16
            radius: Style.key_round ? height / 2 : Style.radius(3)
            color: key_cap.orb || root.active ? "transparent" : Style.key_bg
            border.width: key_cap.orb ? 0 : key_cap.ring_width
            border.color: root.active ? root.ink : Style.key_border

            MateriaOrb {
                // The orb is the accent color, so it would vanish into a latched fill.
                visible: key_cap.orb && !root.active
                anchors.fill: parent
                color: key_cap.orb ? Style.materia.key : "transparent"
            }

            Text {
                id: key_label
                anchors.centerIn: parent
                text: root.key_hint
                color: root.active ? root.ink : Style.key_fg
                font.bold: key_cap.orb || Style.mono_font === Style.font_family
                font.family: KeyHints.cap_font_family(Style)
                font.pixelSize: KeyHints.cap_font_px(Style)
            }
        }
    }

    MouseArea {
        id: mouse_area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.activated()
    }
}
