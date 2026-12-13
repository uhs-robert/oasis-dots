import QtQuick
import qs.theme
import qs.ui
import qs.ui.frames

// One window in the Reticle overview: an outlined rectangle with its class name at the top left, an optional mark badge
// at the top right and a voice-number badge at the bottom right. The window's thumbnail fills the outline, with the
// label and badges on chips above it. A ghost has no thumbnail: it marks where a carried window would land.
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
    // The thumbnail's source window, its fallback icon and its capture policy, passed through to WindowThumbnail.
    property var toplevel: null
    property string icon_source: ""
    property bool thumb_active: false
    property bool thumb_live: false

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

    // No picture in a sliver: it would only be noise and costs a capture.
    readonly property bool has_thumb: !root.ghost && root.width >= 12 && root.height >= 10
    // Lit windows keep a mat of selection fill around the picture so the selection cue survives over it.
    readonly property real thumb_inset: root.selected || root.swap ? 3 : 1
    readonly property bool mark_shown: !root.ghost && root.mark > 0 && root.height >= 16 && root.width >= 12
    // The label stops before the mark badge, which would otherwise sit over its right end.
    readonly property real label_reserve: root.mark_shown ? Math.max(mark_text.implicitHeight + Style.px(2), mark_text.implicitWidth + Style.px(6)) + root.badge_gap : 0
    readonly property bool label_shown: root.label !== "" && root.height >= Style.px(18) && root.width >= Style.px(30)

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

    WindowThumbnail {
        visible: root.has_thumb
        anchors.fill: parent
        anchors.margins: root.thumb_inset
        toplevel: root.toplevel
        icon_source: root.icon_source
        active: root.thumb_active && root.has_thumb
        live: root.thumb_live
        icon_size: Math.min(width, height) * 0.45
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

    // Backing for the label so it reads over any picture. An inverse style inks lit text in selection_fg, which needs
    // selection_bg behind it.
    Rectangle {
        visible: root.label_shown && !root.ghost
        x: Style.px(6) - Style.px(3)
        y: Style.px(4) - 1
        width: Math.min(label_text.contentWidth + Style.px(6), root.width - x - root.label_reserve - 1)
        height: label_text.implicitHeight + 2
        color: root.inverted ? Style.selection_bg : Qt.alpha(Style.pal.bg_crust, 0.8)
    }

    Text {
        id: label_text
        visible: root.label_shown
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Style.px(6)
        anchors.rightMargin: Style.px(6) + root.label_reserve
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
        visible: root.mark_shown
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.badge_gap
        width: Math.max(height, mark_text.implicitWidth + Style.px(6))
        height: mark_text.implicitHeight + Style.px(2)
        color: root.inverted ? Style.selection_bg : Style.pal.bg_crust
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
