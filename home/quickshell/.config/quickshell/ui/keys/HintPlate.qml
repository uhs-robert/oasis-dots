import QtQuick
import qs.theme
import qs.ui.frames

// The plate a hint bar sits on, sized to its one child (the content) with the style's frame colours and inner ring. Where
// it goes is up to the caller.
Rectangle {
    id: root
    default property alias contents: holder.data
    // Draws no fill, border or ring, for a plate that sits on a surface which already has its own (a frame drawer's body).
    property bool plain: false
    readonly property Item content: holder.children.length > 0 ? holder.children[0] : null
    // A ring needs more room than the plain plate's 14 and 8, or it crowds the keys.
    readonly property bool ringed: !root.plain && Style.frame_inset_width > 0
    readonly property int pad_x: root.ringed ? Math.max(14, Style.inset_pad + 10) : 14
    readonly property int pad_y: root.ringed ? Style.inset_pad + 6 : 8

    implicitWidth: (root.content ? root.content.width : 0) + 2 * root.pad_x
    implicitHeight: (root.content ? root.content.implicitHeight : 0) + 2 * root.pad_y
    radius: Style.frame_radius
    color: root.plain ? "transparent" : Style.frame_color
    border.width: root.plain ? 0 : Style.frame_border_width
    border.color: Style.frame_border_color
    FrameInset {
        visible: root.ringed
        top_radius: root.radius
        bottom_radius: root.radius
    }
    Item {
        id: holder
        anchors.fill: parent
    }
}
