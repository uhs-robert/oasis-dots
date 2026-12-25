import QtQuick
import qs.theme
import qs.ui.effects

// FF7's grid_tile_art for a timeline block: a slot tinted in a materia colour, holding its orb.
Item {
    id: root

    property var tile: null
    readonly property real lead_room: Math.round(Style.px(24))
    readonly property bool picked: root.tile ? root.tile.picked : false
    readonly property bool mark: root.tile ? root.tile.now_mark : false
    // The cache names no calendar, so the colours take turns down the day.
    // The guard covers a style switch, when the outgoing art outlives its tokens for a frame.
    readonly property color tone: Style.materia.days ? Style.materia.days[["green", "blue", "purple", "yellow", "red"][Math.max(0, root.tile ? root.tile.index : 0) % 5]] : Style.text_accent

    Rectangle {
        visible: root.mark
        anchors.fill: parent
        radius: width / 2
        color: Style.pal.today
    }

    Rectangle {
        visible: !root.mark
        anchors.fill: parent
        radius: Math.min(4, height / 2)
        border.width: root.picked ? 2 : 1
        border.color: root.picked ? Theme.fg_strong : Qt.alpha(root.tone, 0.75)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(root.tone, 0.42) }
            GradientStop { position: 1; color: Qt.alpha(root.tone, 0.1) }
        }

        MateriaOrb {
            x: Math.round(Style.px(7))
            y: Math.round(((root.tile ? root.tile.line_band : 0) - height) / 2)
            width: Math.round(Style.px(12))
            height: width
            glow: false
            color: root.tone
        }
    }
}
