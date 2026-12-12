import QtQuick
import qs.theme

// The mode chip at the left of a hint bar: the mode's name in the title style, with any status lines given as children
// stacked under it, or set beside it on one line with `inline` (a bar laid out above its groups).
Rectangle {
    id: root
    property string title: ""
    property bool inline: false
    // Reticle: an outlined accent box with the name in spaced caps, no fill.
    property bool outlined: false
    default property alias lines: block.data
    // The width it takes stacked, whatever `inline` is, so a caller can pick a layout without a binding loop.
    readonly property real stacked_width: {
        let widest = 0;
        for (const child of block.children) {
            if (child.visible) widest = Math.max(widest, child.implicitWidth);
        }
        return widest + 24;
    }

    width: block.implicitWidth + 24
    height: block.implicitHeight + 14
    radius: root.outlined ? 0 : Math.min(Style.frame_radius, 4)
    color: root.outlined ? Qt.alpha(Style.text_accent, 0.14) : Style.title_bg
    border.width: root.outlined ? 1 : 0
    border.color: Style.text_accent
    Grid {
        id: block
        anchors.centerIn: parent
        // Enough columns for every line, so `inline` keeps them on one row.
        columns: root.inline ? 8 : 1
        columnSpacing: 12
        rowSpacing: 2
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        Text {
            text: root.title
            color: root.outlined ? Style.text_accent : Style.title_fg
            font.family: root.outlined ? Style.number_font : Style.title_font_family
            font.pixelSize: root.outlined ? Style.fs(-3) : Style.fs(0)
            font.bold: !root.outlined
            font.letterSpacing: root.outlined ? 2 : 0
            font.capitalization: root.outlined ? Font.AllUppercase : Font.MixedCase
        }
    }
}
