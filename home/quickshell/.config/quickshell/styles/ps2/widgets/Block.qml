import QtQuick
import qs.theme

// A PS2 browser block: a translucent slab with a lit top edge, floating on a soft shadow; the selected one glows.
Item {
    id: root

    property bool selected: false
    // The colour a special workspace wears in place of the state colours; transparent for a normal one.
    property color mark: "transparent"
    readonly property bool marked: root.mark.a > 0
    property color line_color: Qt.alpha(root.marked ? root.mark : Theme.theme_primary_light, root.selected ? (root.marked ? 0.8 : 0.5) : root.marked ? 0.5 : 0.16)
    property real radius: 6

    Rectangle {
        x: 2
        y: 3
        width: parent.width
        height: parent.height
        radius: root.radius
        color: Qt.alpha(Theme.bg_shadow, 0.35)
    }

    Rectangle {
        visible: root.selected
        anchors.fill: parent
        anchors.margins: -3
        radius: root.radius + 3
        color: Qt.alpha(root.marked ? root.mark : Theme.theme_primary, 0.16)
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        border.width: 1
        border.color: root.line_color
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(root.marked ? root.mark : Theme.theme_primary, root.selected ? 0.3 : 0.12) }
            GradientStop { position: 1; color: Qt.alpha(root.marked ? root.mark : Theme.theme_primary_strong, root.selected ? 0.16 : 0.05) }
        }
    }

    Rectangle {
        x: root.radius
        y: 1
        width: parent.width - root.radius * 2
        height: 1
        color: Qt.alpha(Theme.fg_strong, root.selected ? 0.35 : 0.12)
    }
}
