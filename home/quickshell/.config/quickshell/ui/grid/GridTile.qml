import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.frames
import "../frames/Corners.js" as Corners

// The box behind a grid popup's tile (the tray cell, a reading, a slot, a calendar day, a launch row): the style's own
// border, corner profile (Corners.js, so pixel and chamfer styles stair-step) and inner ring (FrameInset), with the
// selection fill and accent edge when `picked`. Draws only the box; the caller lays its content over it and handles the pointer.
// A style may name a `grid_select_art` widget ("<style>/<File>.qml", given this tile as `tile`) that draws over the picked tile;
// its `cursor_room` property is the room it takes at the left (a cursor), which callers add to their content margin.
// The tile art may likewise declare a `lead_room` (a mark at the left that the text must clear); `art_room` is that room, 0 without it.
// A style may also name tile art by `kind` (grid_tile_art) that draws the box in place of the border and fill.
// Kind "block" (an event on the calendar's timeline) never takes the "tile" art: a style without a `block` entry gets
// PlainBlock. Its art also gets the block's inputs below, and may declare a `trail_room` beside `lead_room`.
// The caller hands the tile its `label` and `key`; the tile draws them only when the style sets them into the top border
// (grid_label_place "border", see label_in_border), and the caller then leaves its own label and key out.
// A picker builds tiles as it scrolls, and a hidden Shape or Text still costs its creation, so a part most tiles hide
// (the border labels here, the dashed edge in the tile art) sits in a Loader.
// `small` is a box inside a tile (a glyph box, a key cap): a one pixel line, no ring, and the corner radius capped to the box.
// `plain` is the square one pixel Reticle box in any style, for a tile drawn outside the grid popups (an overview slot, a launcher card).
// `outline_only` marks a picked tile by its edge and cursor alone, for content whose text cannot follow an inverse fill.
Item {
    id: root

    property bool picked: false
    property bool hovered: false
    // The pointer is over a clickable tile, for tile art that marks it; unlike `hovered` it leaves the tile's line alone.
    // The caller tracks it on a parent of the tile's content, since rich text over a tile keeps the pointer from it.
    property bool pointer_over: false
    property bool small: false
    property bool plain: false
    property bool outline_only: false
    // What the tile shows, for a style's tile art (grid_tile_art): reading, slot, button, launch, day, event, app,
    // detail, countdown, tray, or a popup's own kind (charge, bt_device, bt_nearby...). `index` is its place in its row or grid.
    property string kind: ""
    property int index: -1
    // A block's length in quarter hours (0 for all day), where its start falls down the rail (0-1) and the height of
    // the band at its top that holds the first line of text, for marks to centre on. `now_mark` asks the same art for the dot at the head of the now line instead.
    property int quarters: 0
    property real day_fraction: 0
    property real line_band: root.height
    property bool now_mark: false
    // A "day" tile of the timeline's week strip: it looks like any day, but has no corner free for a select art's cursor.
    property bool week_strip: false
    readonly property bool block: root.kind === "block"
    // An empty slot: the caller draws its dashed edge, so the tile draws nothing unless the style's tile art draws it.
    property bool dashed: false
    property string label: ""
    property color label_color: Style.text_muted
    property string key: ""
    // Reticle keeps square tiles in its popups whatever the frame corner is; the tray cell turns this off to follow the corner.
    property bool keep_square: Style.grid_square
    readonly property color base_line: root.picked ? Style.text_accent : root.hovered ? Style.text_fg : root.own_border ? Style.frame_border_color : Qt.alpha(Style.text_fg, 0.4)
    // A caller that repaints the line (a danger edge, a key cap on an inverse selection) binds this.
    property color line_color: root.base_line

    // A style's inner ring (NES, SNES, FF7) eats into a small tile on both sides; the content margin adds it.
    readonly property real ring: !root.small && !root.plain && !root.block && Style.frame_inset_width > 0 ? Style.inset_pad : 0
    // The style's border, or a faint line where it has none and no inner ring either (ps2, gameboy).
    readonly property real edge: root.small || root.plain ? 1 : Style.frame_border_width > 0 ? Style.frame_border_width : root.ring > 0 ? 0 : 1
    // The cursor needs a line of its own only where the style draws no border (NES keeps just its inner ring).
    readonly property real line: root.picked && (root.edge === 0 || root.outline_only) ? Math.max(2, root.edge) : root.edge
    readonly property color fill: root.picked && !root.outline_only ? Style.selection_bg : "transparent"
    // Reticle keeps its faint ink line: its frame_border_color is fainter than the boxes always drew.
    readonly property bool own_border: !root.small && !root.plain && Style.frame_border_width > 0 && Style.frame_border_color.a > 0 && Style.popup_layout !== "reticle"
    // The frame's corner profile where it is drawn or Style.corner_style_chosen, else the style's own rounding
    // (frame_radius). Small boxes cap the radius.
    readonly property bool profiled: Style.screen_frame_on || Style.corner_style_chosen
    readonly property real radius: root.plain || root.keep_square ? 0 : Math.min(Style.frame_radius > 0 ? Style.frame_radius : root.profiled && (Style.corner_style === "pixel" || Style.corner_style === "chamfer") ? 8 : 0, Math.round(Style.px(10)), Math.min(root.width, root.height) / (root.small ? 3 : 2))
    readonly property string corner: root.radius > 0 ? (root.profiled ? Style.corner_style : "round") : "square"
    // The outline runs half a pixel inside the item: on the edge itself the outer half of the stroke is clipped.
    readonly property var outline: Corners.box_outline(root.corner, root.radius, Style.corner_profile.step, root.width - root.line, root.height - root.line).map(p => Qt.point(p[0] + root.line / 2, p[1] + root.line / 2))

    // A square box is a Rectangle, as the popups' boxes always were; the stroked polyline below would anti-alias its line a shade differently.
    readonly property bool as_rectangle: root.plain || root.keep_square

    readonly property string art: root.small || root.plain ? "" : Style.grid_tile_art[root.kind] || (root.block ? "" : Style.grid_tile_art.tile || "")
    readonly property bool label_in_border: Style.grid_label_place === "border" && !root.small && !root.plain
    // The select art's left room while it is drawn; 0 when the style's art declares none.
    readonly property real cursor_room: select_art.item && select_art.item.cursor_room > 0 ? select_art.item.cursor_room : 0

    readonly property real art_room: art_loader.item && art_loader.item.lead_room > 0 ? art_loader.item.lead_room : 0

    // The greys for text on this tile. Tile art whose fill is too strong for them sets `ink_lifted` and gives brighter
    // `muted_ink` and `dim_ink`.
    readonly property bool ink_lifted: !!(art_loader.item && art_loader.item.ink_lifted)
    readonly property color muted_ink: root.ink_lifted ? art_loader.item.muted_ink : Style.text_muted
    readonly property color dim_ink: root.ink_lifted ? art_loader.item.dim_ink : Style.text_dim

    readonly property real trail_room: art_loader.item && art_loader.item.trail_room > 0 ? art_loader.item.trail_room : 0

    Loader {
        id: art_loader
        anchors.fill: parent
        active: (root.art !== "" || root.block) && root.visible
        source: root.art !== "" ? StyleArt.widget_url(root.art) : Qt.resolvedUrl("PlainBlock.qml")
        onLoaded: item.tile = root
    }

    Rectangle {
        visible: root.as_rectangle && root.art === "" && !root.dashed && !root.block
        anchors.fill: parent
        color: root.fill
        border.width: root.line
        border.color: root.line_color
    }

    Loader {
        anchors.fill: parent
        active: !root.as_rectangle && root.art === "" && !root.dashed && !root.block

        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: root.line > 0 ? root.line : -1
                strokeColor: root.line_color
                fillColor: root.fill
                joinStyle: ShapePath.MiterJoin
                PathPolyline { path: root.outline }
            }
        }
    }

    // A style's own mark on the picked tile (a bar, brackets, a hand), named by grid_select_art; none draws nothing extra.
    Loader {
        id: select_art
        anchors.fill: parent
        z: item ? item.z : 0
        active: root.picked && !root.small && !root.plain && Style.grid_select_art !== ""
        source: StyleArt.widget_url(Style.grid_select_art)
        onLoaded: item.tile = root
    }

    FrameInset {
        visible: !root.small && !root.plain && Style.frame_inset_width > 0 && root.art === "" && !root.dashed && !root.block
        edge: root.edge
        top_radius: root.corner === "round" ? root.radius : 0
        bottom_radius: root.corner === "round" ? root.radius : 0
    }

    // The label and key set into the top border: each on a patch of the popup fill (frame_color) that cuts the line,
    // the picked tile's label as a chip in its line color.
    component BorderText: Rectangle {
        id: patch
        property string text: ""
        property color ink: Style.text_muted
        property bool chip: false
        y: Math.round((root.line - patch.height) / 2)
        width: border_text.implicitWidth + Math.round(Style.px(8))
        height: border_text.implicitHeight
        color: patch.chip ? root.line_color : Style.frame_color

        Text {
            id: border_text
            anchors.centerIn: parent
            text: patch.text
            color: patch.chip ? Style.frame_color : patch.ink
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-5)
            font.weight: patch.chip ? Font.Bold : Font.Normal
            font.letterSpacing: Style.grid_tracking
        }
    }

    Loader {
        active: root.label_in_border && root.label !== ""
        x: Math.round(Style.px(10)) + root.ring

        sourceComponent: BorderText {
            text: root.label
            ink: root.label_color
            chip: root.picked
        }
    }

    Loader {
        active: root.label_in_border && root.key !== ""
        x: root.width - width - Math.round(Style.px(8)) - root.ring

        sourceComponent: BorderText {
            text: Style.chip_brackets ? "[" + root.key + "]" : root.key
            // A caller's repainted line (Power Off's red edge) colors the key too.
            ink: root.picked || !Qt.colorEqual(root.line_color, root.base_line) ? root.line_color : Style.text_accent
        }
    }
}
