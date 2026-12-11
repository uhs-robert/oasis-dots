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
    // The workspace tile is selected: under an inverse-selection style its fill is the accent, so every window in it
    // draws its ink in the selection ink, lit or not.
    property bool workspace_selected: false

    readonly property bool lit: root.selected || root.swap || root.ghost
    // Inverse-selection styles make the selection fill the accent color, so a lit window draws its edge and ink in the
    // style's selection ink, as CardSlot does.
    readonly property bool inverted: (root.lit || root.workspace_selected) && Style.selection_inverse
    readonly property color accent: root.inverted ? Style.selection_fg : Style.text_accent
    // Shrinks with the window so a small window or the filmstrip still shows its badges. The width term keeps a
    // multi-digit voice number inside a narrow window (about 0.6 em per digit, with room for the badge padding).
    readonly property real badge_px: Math.max(6, Math.min(Style.fs(-5), root.height * 0.35,
        (root.width - Style.px(6) - 2 * root.badge_gap) / (0.6 * Math.max(1, String(root.voice_n).length))))
    readonly property real badge_gap: root.height >= Style.px(22) ? Style.px(4) : 1

    opacity: root.picked ? 0.45 : root.dimmed ? 0.2 : 1

    Rectangle {
        anchors.fill: parent
        visible: !root.swap && !root.ghost
        color: root.selected ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.inverted ? root.accent : root.selected || root.mark > 0 ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)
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
                    color: root.accent
                }
            }
        }
    }

    CornerBrackets {
        anchors.fill: parent
        visible: root.selected
        color: root.accent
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
        color: root.inverted ? Style.selection_fg : root.lit ? Style.text_fg : Style.text_muted
        font.family: Style.number_font
        font.pixelSize: root.badge_px
        font.letterSpacing: 1
    }

    // The check stands alone while voice numbers show: the order would be a second number on the window.
    Rectangle {
        visible: !root.ghost && root.mark > 0 && root.height >= 16 && root.width >= 12
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.badge_gap
        width: Math.max(height, mark_text.implicitWidth + Style.px(6))
        height: mark_text.implicitHeight + Style.px(2)
        color: "transparent"
        border.width: 1
        border.color: root.accent

        Text {
            id: mark_text
            anchors.centerIn: parent
            text: "✓" + (root.show_numbers ? "" : root.mark)
            color: root.accent
            font.family: Style.number_font
            font.pixelSize: root.badge_px
        }
    }

    Rectangle {
        visible: !root.ghost && root.show_numbers && root.voice_n > 0 && root.height >= 10 && root.width >= 12
                 && width + 2 * root.badge_gap <= root.width
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.badge_gap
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
