import QtQuick
import qs.theme
import qs.ui.frames

// One window in the peak overview: an outlined rectangle with its class name at the top left, an optional mark badge
// at the top right and a voice-number badge at the bottom right. No fill and no thumbnail, as the Peak look has none.
Item {
    id: root

    property string label: ""
    property bool selected: false
    property bool picked: false
    // The window a workspace swap would trade with: a dashed accent edge.
    property bool swap: false
    property bool dimmed: false
    // Order in the marked set, 0 when unmarked.
    property int mark: 0
    property int voice_n: 0
    property bool show_numbers: false
    // A ghost drawn where a carried window would land: dashed and lit, with no badges.
    property bool ghost: false

    readonly property bool lit: root.selected || root.swap || root.ghost
    readonly property real badge_px: Style.fs(-5)
    readonly property bool roomy: root.height >= Style.px(34) && root.width >= Style.px(48)

    opacity: root.picked ? 0.45 : root.dimmed ? 0.2 : 1

    Rectangle {
        anchors.fill: parent
        visible: !root.swap && !root.ghost
        color: root.selected ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.selected || root.mark > 0 ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)
    }

    Rectangle {
        anchors.fill: parent
        visible: root.swap || root.ghost
        color: Style.selection_bg
    }

    // A dashed edge is short segments along each side, as CardSlot draws its empty slot.
    Repeater {
        model: root.swap || root.ghost ? 4 : 0

        Item {
            id: side
            required property int index
            readonly property bool horizontal: index < 2
            x: index === 3 ? root.width - 1 : 0
            y: index === 1 ? root.height - 1 : 0
            width: horizontal ? root.width : 1
            height: horizontal ? 1 : root.height

            Repeater {
                model: Math.ceil((side.horizontal ? side.width : side.height) / 6)

                Rectangle {
                    required property int index
                    x: side.horizontal ? index * 6 : 0
                    y: side.horizontal ? 0 : index * 6
                    width: side.horizontal ? 3 : 1
                    height: side.horizontal ? 1 : 3
                    color: Style.text_accent
                }
            }
        }
    }

    CornerBrackets {
        anchors.fill: parent
        visible: root.selected
        color: Style.text_accent
        inset: 2
        arm: Math.max(3, Math.min(Style.px(8), root.width / 4, root.height / 4))
        all_corners: true
    }

    Text {
        visible: root.label !== "" && root.height >= Style.px(18) && root.width >= Style.px(30)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Style.px(6)
        anchors.rightMargin: Style.px(6)
        anchors.topMargin: Style.px(4)
        elide: Text.ElideRight
        text: root.label
        color: root.lit ? Style.text_fg : Style.text_muted
        font.family: Style.number_font
        font.pixelSize: root.badge_px
        font.letterSpacing: 1
    }

    // The check stands alone while voice numbers show: the order would be a second number on the window.
    Rectangle {
        visible: !root.ghost && root.mark > 0 && root.roomy
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.px(4)
        width: Math.max(height, mark_text.implicitWidth + Style.px(6))
        height: mark_text.implicitHeight + Style.px(2)
        color: "transparent"
        border.width: 1
        border.color: Style.text_accent

        Text {
            id: mark_text
            anchors.centerIn: parent
            text: "✓" + (root.show_numbers ? "" : root.mark)
            color: Style.text_accent
            font.family: Style.number_font
            font.pixelSize: root.badge_px
        }
    }

    Rectangle {
        visible: !root.ghost && root.show_numbers && root.voice_n > 0 && root.height >= Style.px(22) && root.width >= Style.px(26)
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Style.px(4)
        width: Math.max(height, number_text.implicitWidth + Style.px(6))
        height: number_text.implicitHeight + Style.px(2)
        color: Style.pal.bg_crust
        border.width: 1
        border.color: Style.text_accent

        Text {
            id: number_text
            anchors.centerIn: parent
            text: String(root.voice_n)
            color: Style.text_accent
            font.family: Style.number_font
            font.pixelSize: root.badge_px
        }
    }
}
