import QtQuick
import QtQuick.Shapes
import Quickshell.Hyprland
import qs.theme
import "DrawerGeometry.js" as Drawer

// A drawer's shape (DrawerGeometry.js) in the screen frame's material: the fill and the frame's rim and inset line
// round it, open on the attached side. It draws nothing outside its surface and nothing inside the body but the fill,
// a popup's panel art and the frame's dither and scanlines on them.
Item {
    id: root

    required property var layout
    property string screen_name: ""
    // The line is lit on the focused monitor only, switching with the frame's (ScreenFrame).
    readonly property bool focused: !!Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === root.screen_name
    // With translucent islands the fill takes their opacity and covers only the hole, so it never stacks on the frame's
    // own fill; the frame and the strip leave their lines out under the window (ScreenFrames.drawer_windows). Otherwise it
    // is opaque and the cover strip hides the lines.
    property bool translucent: false
    // The screen frame's layout (FrameGeometry.frame_layout). A drawer hung from a bar's own edge continues that strip's
    // shade; on any other edge the frame is flat strip_color, so it stays flat.
    property var frame: null
    readonly property real strip_thickness: root.frame && Style.strip_shape && Style.frame_shade.a > 0 ? root.frame.bar_edges[root.layout.edge] || 0 : 0
    property color fill_color: root.translucent ? Style.island_fill(Style.strip_color) : Style.strip_color
    // Where the drawer's rows lie in the screen frame's canonical frame (Drawer.texture_origin); the dither and
    // scanlines tile from there so they run on from the bands across the join.
    property var texture_origin: ({ x: 0, y: 0, flipped: false })
    // A popup's drawer, not a toast's or the submap hint bar's: the body takes the style's top glow (CRT) or window
    // gradient (FF7), and where StyledFrame dithers the content it leaves the body's dither to that, which would
    // otherwise double on the background. Both scanlines stay: CRT's two are different lines, and only the bar's shows
    // on the background.
    property bool popup: false
    // Neovim's float has its own fill, darker than fill_color: a popup's body keeps it, without the float's border.
    readonly property color body_color: root.popup && Style.border_title ? Style.frame_color : "transparent"
    // StyledFrame.glow_fit_height.
    property bool glow_fit_height: true
    // How far from the attached edge the rim and inset line run, for a body that draws its own edge; negative for all.
    property real lines_depth: -1
    property int rim_width: Style.bar_border_width
    property color rim_color: Style.screen_frame_rim_color(root.focused)
    property real inset_gap: Style.bar_inset_gap
    property real inset_width: Style.bar_inset_width
    property color inset_color: Style.screen_frame_inset_color(root.focused)
    // How far in from the drawer's outline the rim and inset line reach.
    readonly property real line_depth: Math.max(root.rim_width, root.inset_gap + root.inset_width)
    Behavior on rim_color {
        ColorAnimation { duration: 200 }
    }
    Behavior on inset_color {
        ColorAnimation { duration: 200 }
    }

    readonly property var fill_points: (root.translucent ? Drawer.hole_fill_loop(root.layout) : Drawer.fill_loop(root.layout))
    readonly property bool gradient_on: root.popup && Style.window_gradient.length > 0
    readonly property bool glow_on: root.popup && Style.frame_glow.a > 0
    readonly property bool body_filled: root.glow_on || root.body_color.a > 0
    function body_points() {
        return Drawer.window_loop(root.layout, Drawer.body_loop(root.layout)).map(p => Qt.point(p[0], p[1]));
    }
    // The fill as the textures lay it out: in the drawer's frame, but in window coordinates on a side edge so the
    // scanlines stay horizontal like the frame's.
    readonly property var texture_points: Drawer.texture_loop(root.layout, root.fill_points)
    readonly property var drawer_matrix: root.matrix_of(Drawer.drawer_affine(root.layout))
    readonly property var texture_matrix: root.matrix_of(Drawer.texture_affine(root.layout))
    readonly property real scanline_period: Style.scanline_period
    readonly property var texture_phase: Drawer.texture_phase(root.texture_origin, root.scanline_period)

    // For the caller's content and input region, in the surface's coordinates.
    readonly property rect body_rect: {
        const r = Drawer.body_rect(root.layout);
        return Qt.rect(r.x, r.y, r.width, r.height);
    }

    function matrix_of(m) {
        return Qt.matrix4x4(m[0], m[2], 0, m[4], m[1], m[3], 0, m[5], 0, 0, 1, 0, 0, 0, 0, 1);
    }

    implicitWidth: root.layout.surface.width
    implicitHeight: root.layout.surface.height

    Item {
        width: root.layout.length
        height: root.layout.depth
        transform: Matrix4x4 { matrix: root.drawer_matrix }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillColor: root.fill_color
                fillGradient: root.strip_thickness > 0 ? shade : null
                // No translucent fill may lie on another, so the fill leaves the body to what is painted there (odd-even).
                PathMultiline {
                    paths: {
                        const fill = [root.fill_points.map(p => Qt.point(p[0], p[1]))];
                        return root.translucent && (root.gradient_on || root.body_filled) ? fill.concat([Drawer.body_loop(root.layout).map(p => Qt.point(p[0], p[1]))]) : fill;
                    }
                }
            }

            // The window's top lies `cover` px inside the strip, so the shade starts that far down it and reaches fill_color
            // at the seam, where the strip's own shade ends.
            BandShade {
                id: shade
                shade_color: root.translucent ? Style.island_fill(Style.frame_shade) : Style.frame_shade
                color: root.fill_color
                thickness: root.strip_thickness
                offset: root.strip_thickness - root.layout.cover
            }
        }
    }

    // Both are laid out in window coordinates, so they stay upright on every edge.
    Loader {
        active: root.gradient_on
        sourceComponent: Shape {
            id: window_gradient
            // WindowGradient's CSS 135deg line across the body.
            readonly property rect box: root.body_rect
            readonly property real reach: (box.width + box.height) / 4
            readonly property real mid_x: box.x + box.width / 2
            readonly property real mid_y: box.y + box.height / 2
            function stop(i) {
                return Style.window_gradient[Math.min(i, Style.window_gradient.length - 1)];
            }
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillGradient: LinearGradient {
                    x1: window_gradient.mid_x - window_gradient.reach
                    y1: window_gradient.mid_y - window_gradient.reach
                    x2: window_gradient.mid_x + window_gradient.reach
                    y2: window_gradient.mid_y + window_gradient.reach
                    GradientStop { position: window_gradient.stop(0)[0]; color: Style.island_fill(window_gradient.stop(0)[1]) }
                    GradientStop { position: window_gradient.stop(1)[0]; color: Style.island_fill(window_gradient.stop(1)[1]) }
                    GradientStop { position: window_gradient.stop(2)[0]; color: Style.island_fill(window_gradient.stop(2)[1]) }
                }
                PathPolyline { path: root.body_points() }
            }
        }
    }

    // One fill, glow and base together, so Island opacity applies to it once.
    Loader {
        active: root.body_filled
        sourceComponent: Shape {
            id: body_fill
            readonly property rect box: root.body_rect
            readonly property color base: root.body_color.a > 0 ? root.body_color : Style.strip_color
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillColor: Style.island_fill(body_fill.base)
                // StyledFrame's top glow, reaching the base where that one reaches its frame colour.
                fillGradient: root.glow_on ? glow : null
                PathPolyline { path: root.body_points() }
            }

            RadialGradient {
                id: glow
                centerX: body_fill.box.x + body_fill.box.width / 2
                centerY: body_fill.box.y
                focalX: centerX
                focalY: centerY
                centerRadius: root.glow_fit_height ? Math.max(body_fill.box.width * 0.6, Math.min(body_fill.box.height, 420)) : body_fill.box.width * 0.6
                focalRadius: 0
                GradientStop { position: 0; color: Style.island_fill(Qt.tint(body_fill.base, Style.frame_glow)) }
                GradientStop { position: 0.72; color: Style.island_fill(body_fill.base) }
            }
        }
    }

    // The bands' texture (ScreenFrame). Under the lines.
    DrawerTexture {
        layout: root.layout
        loop: root.texture_points
        // StyledFrame's condition for the dither over the content.
        dither_loop: root.popup && Style.dither.a > 0 ? Drawer.texture_loop(root.layout, Drawer.fill_outside_content(root.layout, root.fill_points, root.line_depth)) : root.texture_points
        matrix: root.texture_matrix
        phase: root.texture_phase
        period: root.scanline_period
        dither_color: Style.island_fill(Qt.alpha(Style.dither, Math.min(1, Style.dither.a * 2.2)))
        scanline_color: Style.island_fill(Style.bar_scanline_color)
    }

    Item {
        width: root.layout.length
        height: root.layout.depth
        transform: Matrix4x4 { matrix: root.drawer_matrix }

        Item {
            width: root.layout.length
            height: root.lines_depth < 0 ? root.layout.depth : root.lines_depth
            clip: true

            Loader {
                active: root.inset_width > 0 && root.inset_color.a > 0
                sourceComponent: Shape {
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: root.inset_width
                        strokeColor: root.inset_color
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        joinStyle: ShapePath.MiterJoin
                        miterLimit: 4
                        PathPolyline {
                            path: Drawer.stroke_path(root.layout, root.inset_gap + root.inset_width / 2).map(p => Qt.point(p[0], p[1]))
                        }
                    }
                }
            }

            Loader {
                active: root.rim_width > 0 && root.rim_color.a > 0
                sourceComponent: Shape {
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: root.rim_width
                        strokeColor: root.rim_color
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        joinStyle: ShapePath.MiterJoin
                        miterLimit: 4
                        PathPolyline {
                            path: Drawer.stroke_path(root.layout, root.rim_width / 2).map(p => Qt.point(p[0], p[1]))
                        }
                    }
                }
            }
        }
    }
}
