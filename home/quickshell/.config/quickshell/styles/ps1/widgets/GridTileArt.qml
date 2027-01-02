import QtQuick
import QtQuick.Shapes
import qs.theme

// PS1's grid_tile_art: the BiosPanel card, flat until picked or hovered. A calendar day is the MemBlock, a dark card with a grey border.
Item {
    id: root

    property var tile: null
    readonly property bool picked: root.tile ? root.tile.picked : false
    readonly property bool day: root.tile ? root.tile.kind === "day" : false
    // A caller's explicit line color (Power Off's red edge) wins over the style's own colors.
    readonly property bool overridden: root.tile ? !Qt.colorEqual(root.tile.line_color, root.tile.base_line) && root.tile.line_color.a > 0 : false

    // The kinds that can be clicked but whose caller does not track the pointer (picker cards, Bluetooth blocks and the
    // adapter row). Every other clickable tile sets `hovered` itself.
    readonly property bool art_tracks_hover: !!root.tile && ["entry", "bt_device", "bt_nearby", "adapter"].indexOf(root.tile.kind) >= 0
    readonly property color muted_ink: card.visible ? card.muted_ink : Style.text_muted

    // A dashed slot draws nothing of its own, so the art draws its muted dashed edge.
    Loader {
        active: !!root.tile && root.tile.dashed
        anchors.fill: parent

        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 1
                strokeColor: root.overridden ? root.tile.line_color : Style.text_muted
                fillColor: "transparent"
                strokeStyle: ShapePath.DashLine
                dashPattern: [4, 3]
                PathPolyline {
                    path: [Qt.point(0.5, 0.5), Qt.point(root.width - 0.5, 0.5), Qt.point(root.width - 0.5, root.height - 0.5), Qt.point(0.5, root.height - 0.5), Qt.point(0.5, 0.5)]
                }
            }
        }
    }

    BiosPanel {
        id: card
        visible: !(root.tile && root.tile.dashed) && !root.day
        anchors.fill: parent
        lit: root.picked
        hovered: !!root.tile && root.tile.hovered
        hoverable: root.art_tracks_hover
        edge: root.overridden ? root.tile.line_color : "transparent"
    }

    MemBlock {
        visible: root.day && !(root.tile && root.tile.dashed)
        anchors.fill: parent
        lit: root.picked
        border.color: root.overridden ? root.tile.line_color : lit ? Theme.theme_primary_light : Style.frame_border_color
    }
}
