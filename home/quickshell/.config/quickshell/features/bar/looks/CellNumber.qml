import QtQuick
import qs.theme

// A workspace's number, or a special one's letter. `implicitWidth` follows the font, so a look sizes its cell from it.
Text {
    id: root

    required property Item cell
    // Shrinks the text to fit this width, for a column's narrow cells; 0 leaves it alone.
    property real max_width: 0

    text: root.cell.label
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    font.family: Style.bar_font_family
    font.bold: true
    font.pixelSize: root.max_width > 0 && metrics.advanceWidth > root.max_width ? Math.floor(root.cell.look.number_size * root.max_width / metrics.advanceWidth) : root.cell.look.number_size

    TextMetrics {
        id: metrics
        text: root.text
        font.family: Style.bar_font_family
        font.bold: true
        font.pixelSize: root.cell.look.number_size
    }
}
