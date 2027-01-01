pragma ComponentBehavior: Bound
import QtQuick
import qs.ui.effects
import "DrawerGeometry.js" as Drawer

// A drawer's dither and scanlines, cut row by row to `loop` since a drawer is not a rectangle. DrawerShape draws one
// under the content in the bar's material, and StyledFrame one over it in the panel's.
Item {
    id: root

    // The drawer's layout, for the surface the tiles cover; `loop` and `matrix` are in DrawerShape's texture frame.
    required property var layout
    required property var loop
    // Each defaults to `loop`.
    property var dither_loop: root.loop
    property var scanline_loop: root.loop
    required property var matrix
    // Drawer.texture_phase, so the tiles run on from the screen frame's across the join.
    required property var phase
    required property real period
    property color dither_color: "transparent"
    property color scanline_color: "transparent"

    width: root.layout.surface.width
    height: root.layout.surface.height
    transform: Matrix4x4 { matrix: root.matrix }

    // The checker tiles from its own origin, so it starts up to one 4 px tile before the drawer to take the phase.
    Loader {
        id: dither_layer
        readonly property real shift_x: root.phase.dither_x
        readonly property real shift_y: root.phase.dither_y
        x: -shift_x
        y: -shift_y
        width: root.width + shift_x
        height: root.height + shift_y
        active: root.dither_color.a > 0
        sourceComponent: Dither {
            row_span: (y0, y1) => {
                const spans = Drawer.fill_row_spans(root.dither_loop, y0 - dither_layer.shift_y, y1 - dither_layer.shift_y);
                return spans.map(s => ({ x: s.x + dither_layer.shift_x, w: s.w }));
            }
            color: root.dither_color
        }
    }

    Repeater {
        id: scanlines
        readonly property var segments: {
            if (root.scanline_color.a <= 0) return [];
            const pieces = [];
            for (let y = root.phase.first_scanline; y < root.height; y += root.period) {
                for (const s of Drawer.fill_row_spans(root.scanline_loop, y, y + 1))
                    pieces.push({ x: s.x, y: y, w: s.w });
            }
            return pieces;
        }
        model: scanlines.segments.length

        Rectangle {
            required property int index
            readonly property var segment: scanlines.segments[index]
            x: segment.x
            y: segment.y
            width: segment.w
            height: 1
            color: root.scanline_color
        }
    }
}
