import QtQuick
import qs.theme

// A bar module's outlined chip (Reticle): a 1px edge (optional at rest), 11px corner ticks that appear on hover, and an alert edge. On a top or bottom bar the parent sets the width and the margins and the chip sets its own height; on a side bar it fills its parent.
Item {
    id: root

    // The height of the icon chips: BarIcon's 1.1 vector fill of the glyph, plus the 5px margin on each side. A module whose content is shorter or taller keeps this height.
    implicitHeight: Math.round(Style.bar_glyph_size * 1.1) + 10

    property bool hovered: false
    property bool alert: false
    // False draws no edge at rest; hover and alert still draw one.
    property bool outline: true

    readonly property color edge: root.alert ? Theme.theme_label : Style.bar_border_color
    readonly property color tick: root.alert ? Theme.theme_label : Theme.theme_primary
    readonly property int tick_length: 11

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: root.outline || root.hovered || root.alert ? 1 : 0
        border.color: root.hovered ? root.tick : root.edge
    }

    Repeater {
        model: root.hovered ? 4 : 0

        Item {
            id: corner
            required property int index
            readonly property bool at_right: index % 2 === 1
            readonly property bool at_bottom: index >= 2
            x: at_right ? root.width - width : 0
            y: at_bottom ? root.height - height : 0
            width: root.tick_length
            height: root.tick_length

            Rectangle {
                x: corner.at_right ? corner.width - width : 0
                y: corner.at_bottom ? corner.height - height : 0
                width: corner.width
                height: 2
                color: root.tick
            }

            Rectangle {
                x: corner.at_right ? corner.width - width : 0
                y: corner.at_bottom ? corner.height - height : 0
                width: 2
                height: corner.height
                color: root.tick
            }
        }
    }
}
