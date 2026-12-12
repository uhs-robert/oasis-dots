pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.frames
import qs.features.screen_select
import qs.features.screenshot

// Reticle dressing for the window, screen and region target: hairline outlines on the rest, and on the pick
// a faint accent edge with corner brackets outside it and a size tag above the top-left corner.
Item {
    id: root

    required property string screen_name
    required property point origin
    required property rect sel
    required property bool mine
    required property bool target_mode

    readonly property color ink: Style.text_fg
    readonly property color ink_40: Qt.alpha(Style.text_fg, 0.4)
    readonly property color ink_22: Qt.alpha(Style.text_fg, 0.22)
    readonly property color accent: Style.text_accent
    readonly property bool full: Screenshot.mode === "screen"
    readonly property bool region: Screenshot.mode === "region"
    readonly property var picked: Screenshot.targets[Screenshot.target_index]
    readonly property string kind: root.region ? "" : root.full ? "screen" : "window"
    readonly property string size_text: Math.round(root.sel.width) + " x " + Math.round(root.sel.height)
    // The label goes in the dim part, so a region reads `760 x 420 PX` and a window `WINDOW FOOT 640 x 380`.
    readonly property string tag_strong: root.region ? root.size_text : root.kind
    readonly property string tag_dim: root.region ? "px" : (root.picked ? root.picked.label : root.screen_name) + " " + root.size_text

    Repeater {
        model: root.target_mode ? Screenshot.targets : []

        Item {
            id: other
            required property var modelData
            required property int index
            visible: other.modelData.screen === root.screen_name && other.index !== Screenshot.target_index && Screenshot.phase === "select"
            x: other.modelData.rect.x
            y: other.modelData.rect.y
            width: other.modelData.rect.width
            height: other.modelData.rect.height

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 1
                border.color: root.ink_22
            }

            LabelPlate {
                target: other_label
            }

            Text {
                id: other_label
                x: 6
                y: 4
                width: Math.min(implicitWidth, other.width - 12)
                elide: Text.ElideRight
                text: other.modelData.label
                color: root.ink
                font.family: Style.mono_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1.3
                font.capitalization: Font.AllUppercase
            }
        }
    }

    Item {
        visible: root.mine
        anchors.fill: parent

        Rectangle {
            x: root.sel.x
            y: root.sel.y
            width: root.sel.width
            height: root.sel.height
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(root.accent, 0.25)
        }

        CornerBrackets {
            x: root.sel.x
            y: root.sel.y
            width: root.sel.width
            height: root.sel.height
            color: root.accent
            inset: -1
            arm: 16
            thickness: 1
            all_corners: true
        }

        LabelPlate {
            target: size_tag
            from: dash
            pad_x: 4
            pad_y: 2
        }

        Rectangle {
            id: dash
            x: size_tag.x - width - 10
            y: size_tag.y + Math.round(size_tag.height / 2)
            width: 10
            height: 1
            color: root.accent
        }

        Row {
            id: size_tag
            readonly property bool above: root.sel.y >= height + 12
            // Clamped so the tag and its plate stay on screen for a selection at the right edge; the dash (20px left of the text, 4px plate padding) keeps the left bound.
            x: Math.max(24, Math.min(root.sel.x + 20, root.width - size_tag.width - 4))
            y: size_tag.above ? root.sel.y - height - 10 : root.sel.y + 10
            spacing: 6

            Text {
                text: root.tag_strong
                color: root.ink
                font.family: Style.mono_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1.3
                font.capitalization: Font.AllUppercase
            }

            Text {
                text: root.tag_dim
                color: root.ink_40
                font.family: Style.mono_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1.3
                font.capitalization: Font.AllUppercase
            }
        }
    }
}
