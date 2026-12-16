import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.frames
import "../frames/Corners.js" as Corners

// The box behind a grid popup's tile (the tray cell, a reading, a slot, a calendar day, a launch row): the style's own
// border, corner profile (Corners.js, so pixel and chamfer styles stair-step) and inner ring (FrameInset), with the
// selection fill and accent edge when `picked`. Draws only the box; the caller lays its content over it and handles the pointer.
// A style may name a `grid_select_art` widget ("<style>/<File>.qml", given this tile as `tile`) that draws over the picked tile.
// `small` is a box inside a tile (a glyph box, a key cap): a one pixel line, no ring, and the corner radius capped to the box.
// `plain` is the square one pixel Reticle box in any style, for a tile drawn outside the grid popups (an overview slot, a launcher card).
Item {
    id: root

    property bool picked: false
    property bool hovered: false
    property bool small: false
    property bool plain: false
    // Reticle keeps square tiles in its popups whatever the frame corner is; the tray cell turns this off to follow the corner.
    property bool keep_square: Style.grid_square
    readonly property color base_line: root.picked ? Style.text_accent : root.hovered ? Style.text_fg : root.own_border ? Style.frame_border_color : Qt.alpha(Style.text_fg, 0.4)
    // A caller that repaints the line (a danger edge, a key cap on an inverse selection) binds this.
    property color line_color: root.base_line

    // A style's inner ring (NES, SNES, FF7) eats into a small tile on both sides; the content margin adds it.
    readonly property real ring: !root.small && !root.plain && Style.frame_inset_width > 0 ? Style.inset_pad : 0
    // The style's border, or a faint line where it has none and no inner ring either (ps2, gameboy).
    readonly property real edge: root.small || root.plain ? 1 : Style.frame_border_width > 0 ? Style.frame_border_width : root.ring > 0 ? 0 : 1
    // The cursor needs a line of its own only where the style draws no border (NES keeps just its inner ring).
    readonly property real line: root.picked && root.edge === 0 ? 2 : root.edge
    // Reticle keeps its faint ink line: its frame_border_color is fainter than the boxes always drew.
    readonly property bool own_border: !root.small && !root.plain && Style.frame_border_width > 0 && Style.frame_border_color.a > 0 && Style.popup_layout !== "reticle"
    // The frame's corner profile where it is drawn or one was picked, else the style's own rounding (frame_radius), so
    // Reticle's boxes stay square until a Corner style is chosen. Small boxes cap the radius.
    readonly property bool profiled: Style.screen_frame_on || Style.corner_style_chosen
    readonly property real radius: root.plain || root.keep_square ? 0 : Math.min(Style.frame_radius > 0 ? Style.frame_radius : root.profiled && (Style.corner_style === "pixel" || Style.corner_style === "chamfer") ? 8 : 0, Math.round(Style.px(10)), Math.min(root.width, root.height) / (root.small ? 3 : 2))
    readonly property string corner: root.radius > 0 ? (root.profiled ? Style.corner_style : "round") : "square"
    // The outline runs half a pixel inside the item: on the edge itself the outer half of the stroke is clipped.
    readonly property var outline: Corners.box_outline(root.corner, root.radius, Style.corner_profile.step, root.width - root.line, root.height - root.line).map(p => Qt.point(p[0] + root.line / 2, p[1] + root.line / 2))

    // A square box is a Rectangle, as the popups' boxes always were; the stroked polyline below would anti-alias its line a shade differently.
    readonly property bool as_rectangle: root.plain || root.keep_square

    Rectangle {
        visible: root.as_rectangle
        anchors.fill: parent
        color: root.picked ? Style.selection_bg : "transparent"
        border.width: root.line
        border.color: root.line_color
    }

    Loader {
        anchors.fill: parent
        active: !root.as_rectangle

        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: root.line > 0 ? root.line : -1
                strokeColor: root.line_color
                fillColor: root.picked ? Style.selection_bg : "transparent"
                joinStyle: ShapePath.MiterJoin
                PathPolyline { path: root.outline }
            }
        }
    }

    // A style's own mark on the picked tile (a bar, brackets, a hand), named by grid_select_art; none draws nothing extra.
    Loader {
        anchors.fill: parent
        active: root.picked && !root.small && !root.plain && Style.grid_select_art !== ""
        source: StyleArt.widget_url(Style.grid_select_art)
        onLoaded: item.tile = root
    }

    FrameInset {
        visible: !root.small && !root.plain && Style.frame_inset_width > 0
        edge: root.edge
        top_radius: root.corner === "round" ? root.radius : 0
        bottom_radius: root.corner === "round" ? root.radius : 0
    }
}
