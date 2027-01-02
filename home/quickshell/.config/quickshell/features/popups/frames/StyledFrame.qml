import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.ui.effects
import qs.theme
import qs.ui.frames
import "../../../ui/frames/DrawerGeometry.js" as Drawer
import "../../../ui/frames/PanelCuts.js" as Cuts
import "../../../ui/frames/FrameOutline.js" as Outline

// The style's frame stack: fill, glass, glow, shade, custom frame, inset, sheen, effects layer, scanlines and dither.
Item {
    id: root

    required property var st
    property real radius: 0
    property real top_left_radius: root.radius
    property real top_right_radius: root.radius
    property real bottom_radius: root.radius
    // The outline's own bottom corners; the inset ring, custom frame and dither keep bottom_radius.
    property real bottom_left_radius: root.bottom_radius
    property real bottom_right_radius: root.bottom_radius
    // The top radius of the inset ring, custom frame and dither.
    property real inner_top_radius: root.radius
    // Their own corners where those differ: a popup beside a side bar squares the corners against the bar.
    property real inner_top_left_radius: root.inner_top_radius
    property real inner_top_right_radius: root.inner_top_radius
    property real inner_bottom_left_radius: root.bottom_radius
    property real inner_bottom_right_radius: root.bottom_radius
    // The corners that touch the bar: every cut-corner outline leaves them square (PanelCuts.js).
    property var square: Cuts.none
    property real inset_top_offset: 0
    property color island_color: root.st.frame_color
    property bool clear_fill: false
    property bool clear_border: false
    property bool glow_fit_height: true
    property real visor_top_cut: 6
    property bool sheen_on: root.st.frame_float > 0
    property color tint_color: root.st.pal.primary_light
    property bool device: false
    // The surface is a frame drawer, whose fill and rim are drawn under it: every layer that paints a panel fill or an outer
    // border or glow stays off; content decor and the texture over the content stay.
    property bool drawer: false
    // The DrawerShape drawn under a drawer's content, laid out in the window; null otherwise.
    property var drawer_shape: null
    // A popup's lock-on (1 is settled): the brackets contract and the content fades in over lockon_content.
    property real lockon: 1
    property real lockon_content: 1
    // The style's open effect (LockOn drives open_progress, 1 at rest, and open_running); see ui/frames/OpenFx.qml.
    property real open_progress: 1
    property bool open_running: false
    // How far an effect that covers only the panel's inner screen sits in from the frame's outer edge.
    property real open_inset: 0
    // A drawer's bar edge, end kinds and free-corner profile, read off its shape for the brackets and the open effect.
    readonly property var drawer_layout: root.drawer && root.drawer_shape ? root.drawer_shape.layout : null
    readonly property string drawer_edge: root.drawer_layout ? root.drawer_layout.edge : ""
    readonly property real drawer_cut: root.drawer_layout ? root.drawer_layout.radius_eff : 0
    readonly property string drawer_corner: root.drawer_layout ? root.drawer_layout.corner : "chamfer"
    readonly property real drawer_step: root.drawer_layout ? root.drawer_layout.radius_step : 1
    readonly property var drawer_kinds: root.drawer_layout ? ({ start: root.drawer_layout.start_kind, end: root.drawer_layout.end_kind }) : null
    // The drawer body's rect in this frame, for the brackets, when the frame is not the body (a side drawer).
    property var drawer_bounds: null
    // The panel grows upward from a bottom bar, which a directional effect follows.
    property bool open_rises: false

    default property alias content: glow_layer.data
    property alias decor: decor_item.data
    property alias overlay: overlay_item.data
    readonly property alias layer_item: glow_layer
    // The item that draws the content on screen: the glow or shadow pass of a layered style, else the layer itself.
    readonly property Item content_view: (glow_view.item as Item) ?? (shadow_view.item as Item) ?? glow_layer

    readonly property color fill_color: root.st.frame_chamfer > 0 || root.st.frame_visor || root.st.custom_frame || root.clear_fill || root.drawer ? "transparent" : root.st.frame_follows_island ? root.island_color : root.st.frame_color
    readonly property real border_width: root.st.frame_visor || root.st.frame_chamfer > 0 || root.st.custom_frame || root.clear_border || root.drawer ? 0 : root.st.frame_border_width
    // The shape the style's frame fills, for the open effect's outline (FrameOutline.js). The drawer is its body, which
    // `drawer_bounds` sizes when the frame is not the body itself.
    readonly property var open_shape: {
        const w = root.drawer && root.drawer_bounds ? root.drawer_bounds.width : root.width;
        const h = root.drawer && root.drawer_bounds ? root.drawer_bounds.height : root.height;
        // The effects round to the inner radii (the corners of the layers inside the border), which differ from the fill's own where a popup squares its top, so the outer radius is inner plus border.
        const bw = root.st.frame_border_width;
        if (root.drawer) return { kind: "drawer", w: w, h: h, edge: root.drawer_edge, kinds: root.drawer_kinds, corner: root.drawer_corner, step: root.drawer_step, cut: root.drawer_cut };
        if (root.st.frame_visor) return { kind: "visor", w: w, h: h, top_cut: root.visor_top_cut, square: root.square };
        if (root.st.slant_frame && !root.device) return { kind: "slant", w: w, h: h, square: root.square };
        if (root.st.frame_octagon > 0) return { kind: "octagon", w: w, h: h, cut: root.st.frame_octagon, square: root.square };
        if (root.st.frame_chamfer > 0) return { kind: "chamfer", w: w, h: h, cut: root.st.frame_chamfer, square: root.square };
        return { kind: "round", w: w, h: h, radii: { top_left: root.inner_top_left_radius + bw, top_right: root.inner_top_right_radius + bw, bottom_right: root.inner_bottom_right_radius + bw, bottom_left: root.inner_bottom_left_radius + bw } };
    }
    // The outline of the area the open effect fills: the frame's, inside its border and `open_inset`, built only while an effect plays.
    readonly property var open_outline: root.open_running ? Outline.area_outline(root.open_shape, Math.max(root.open_inset, root.drawer ? 0 : root.st.frame_border_width)) : []
    // open_shape with the radii the fill itself draws.
    function silhouette() {
        const shape = root.open_shape;
        return shape.kind === "round" ? Object.assign({}, shape, { radii: { top_left: root.top_left_radius, top_right: root.top_right_radius, bottom_right: root.bottom_right_radius, bottom_left: root.bottom_left_radius } }) : shape;
    }
    // The border the open effect cools, as the centre line of the ring the frame's own border draws, in the host's
    // coordinates. A round frame's border takes the fill's outer radii, which differ from the open shape's inner-plus-border
    // radii where a popup squares its top.
    readonly property var open_border_outline: {
        if (!root.open_running || root.border_width <= 0) return [];
        const bw = root.border_width;
        return Outline.area_outline(root.silhouette(), bw / 2).map(p => [p[0] - bw / 2, p[1] - bw / 2]);
    }
    // The frame's outline 1 px inside the host's edge, in the host's coordinates, for an effect that traces it. The
    // host sits `margin` inside the frame's silhouette, so the outline starts 1 px in from the host's origin.
    readonly property var open_edge_outline: root.open_running ? Outline.area_outline(root.open_shape, (root.drawer ? 0 : root.st.frame_border_width) + 1).map(p => [p[0] + 1, p[1] + 1]) : []
    // Explicit corner radii antialias differently from `radius` at fractional scales.
    property bool corner_radii: root.top_left_radius !== root.radius || root.top_right_radius !== root.radius || root.bottom_left_radius !== root.radius || root.bottom_right_radius !== root.radius

    Rectangle {
        visible: !root.corner_radii
        anchors.fill: parent
        color: root.fill_color
        radius: root.radius
        border.width: root.border_width
        border.color: root.st.frame_border_color
    }

    Rectangle {
        visible: root.corner_radii
        anchors.fill: parent
        color: root.fill_color
        topLeftRadius: root.top_left_radius
        topRightRadius: root.top_right_radius
        bottomLeftRadius: root.bottom_left_radius
        bottomRightRadius: root.bottom_right_radius
        border.width: root.border_width
        border.color: root.st.frame_border_color
    }

    // Panel layers stack in one item so a drawer hides them together, whatever each decides for itself.
    Item {
        id: panel_layers
        visible: !root.drawer
        anchors.fill: parent

        VisorGlass {
            anchors.fill: parent
            top_cut: root.visor_top_cut
            square: root.square
        }

        Shape {
            id: frame_glow
            visible: root.st.frame_glow.a > 0
            anchors.fill: parent
            anchors.margins: root.st.frame_border_width

            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: frame_glow.width / 2
                    centerY: 0
                    focalX: frame_glow.width / 2
                    focalY: 0
                    centerRadius: root.glow_fit_height ? Math.max(frame_glow.width * 0.6, Math.min(frame_glow.height, 420)) : frame_glow.width * 0.6
                    focalRadius: 0
                    GradientStop { position: 0; color: root.st.frame_glow }
                    GradientStop { position: 0.72; color: root.st.frame_color }
                }
                PathRectangle { width: frame_glow.width; height: frame_glow.height }
            }
        }

        FrameShade {
            anchors.fill: parent
            anchors.margins: root.st.frame_border_width
            st: root.st
            top_left_radius: Math.max(0, root.top_left_radius - root.st.frame_border_width)
            top_right_radius: Math.max(0, root.top_right_radius - root.st.frame_border_width)
            bottom_left_radius: Math.max(0, root.bottom_left_radius - root.st.frame_border_width)
            bottom_right_radius: Math.max(0, root.bottom_right_radius - root.st.frame_border_width)
            chamfer: root.st.frame_chamfer
            square: root.square
        }

        CustomFrame {
            anchors.fill: parent
            st: root.st
            device: root.device
            lockon: root.lockon
            square: root.square
            top_left_radius: root.inner_top_left_radius
            top_right_radius: root.inner_top_right_radius
            bottom_left_radius: root.inner_bottom_left_radius
            bottom_right_radius: root.inner_bottom_right_radius
        }

        FrameInset {
            st: root.st
            top_left_radius: root.inner_top_left_radius
            top_right_radius: root.inner_top_right_radius
            bottom_left_radius: root.inner_bottom_left_radius
            bottom_right_radius: root.inner_bottom_right_radius
            top_offset: root.inset_top_offset
        }

        Sheen {
            color_top: root.sheen_on ? root.st.sheen : "transparent"
            corner: root.top_left_radius
            edge: root.st.frame_border_width
        }
    }

    Item {
        id: decor_item
        anchors.fill: parent
    }

    // Everything drawn on the frame; styles with a glow or text shadow render it as one layer.
    Item {
        id: glow_layer
        readonly property bool layered: root.st.glow || root.st.text_shadow.a > 0
        anchors.fill: parent
        layer.enabled: glow_layer.layered
        opacity: glow_layer.layered ? 0 : root.lockon_content
    }

    // Loaders rebuild the effects per style; MultiEffects left hidden across a style switch stopped drawing.
    Loader {
        id: glow_view
        anchors.fill: glow_layer
        active: root.st.glow
        sourceComponent: Item {
            MultiEffect {
                anchors.fill: parent
                source: glow_layer
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 0.5
                blurMax: 12
                brightness: 0.2
                colorization: 1
                colorizationColor: root.st.glow_color
            }

            MultiEffect {
                anchors.fill: parent
                source: glow_layer
                autoPaddingEnabled: false
                colorization: root.st.glow_tint
                colorizationColor: root.tint_color
            }
        }
    }

    Loader {
        id: shadow_view
        anchors.fill: glow_layer
        active: !root.st.glow && root.st.text_shadow.a > 0
        sourceComponent: MultiEffect {
            source: glow_layer
            autoPaddingEnabled: false
            shadowEnabled: true
            shadowBlur: 0
            shadowOpacity: 1
            shadowColor: root.st.text_shadow
            shadowHorizontalOffset: 2
            shadowVerticalOffset: 2
        }
    }

    // Tiles from the panel's corner, which in a drawer would move with it and miss the fill's rows.
    Item {
        visible: !root.drawer
        anchors.fill: parent

        Scanlines {
            visible: root.st.scanlines && !root.st.scanline_clip && root.st.frame_octagon <= 0
            anchors.fill: parent
            anchors.margins: root.radius > 0 ? root.st.frame_border_width : 0
            color: root.st.scanline_color
            period: root.st.scanline_period
        }

        Loader {
            active: !root.drawer && root.st.scanlines && root.st.scanline_clip && root.st.frame_octagon <= 0
            sourceComponent: DrawerTexture {
                layout: ({ surface: { width: root.width, height: root.height } })
                loop: Outline.fill_outline(root.silhouette(), root.st.frame_border_width)
                matrix: Qt.matrix4x4()
                phase: ({ dither_x: 0, dither_y: 0, first_scanline: root.st.frame_border_width })
                period: root.st.scanline_period
                scanline_color: root.st.scanline_color
            }
        }

        Dither {
            anchors.fill: parent
            anchors.margins: root.st.frame_border_width
            color: root.st.dither
            top_left_radius: root.inner_top_left_radius
            top_right_radius: root.inner_top_right_radius
            bottom_left_radius: root.inner_bottom_left_radius
            bottom_right_radius: root.inner_bottom_right_radius
        }
    }

    // A drawer's panel texture. Its shape is laid out in the window and this frame rides the drawer's far edge inside the
    // reveal, so it is placed back at the window's origin.
    Loader {
        active: root.drawer && !!root.drawer_shape && (root.st.dither.a > 0 || (root.st.scanlines && root.st.frame_octagon <= 0))
        x: root.parent ? -(root.parent.x + root.x) : 0
        y: root.parent ? -(root.parent.y + root.y) : 0
        sourceComponent: DrawerTexture {
            layout: root.drawer_shape.layout
            loop: Drawer.texture_loop(layout, Drawer.content_loop(layout, root.drawer_shape.line_depth))
            matrix: root.drawer_shape.texture_matrix
            phase: root.drawer_shape.texture_phase
            period: root.drawer_shape.scanline_period
            dither_color: Style.island_fill(root.st.dither)
            scanline_color: root.st.scanlines && root.st.frame_octagon <= 0 ? Style.island_fill(root.st.scanline_color) : "transparent"
        }
    }

    Item {
        id: overlay_item
        anchors.fill: parent
    }

    // A drawer has no FrameTicks, so its lock-on brackets are drawn here, inside the reveal's growing clip. The OSD hands
    // over its drawer too, so a style without brackets gets no edge and builds none.
    DrawerBrackets {
        st: root.st
        edge: root.st.frame_ticks === "brackets" ? root.drawer_edge : ""
        kinds: root.drawer_kinds
        bounds: root.drawer_bounds
        cut: root.drawer_cut
        corner: root.drawer_corner
        step: root.drawer_step
        lockon: root.lockon
    }

    // Last, so an effect covers the content, the title and every texture, in a drawer too (inside its growing clip).
    OpenFx {
        anchors.fill: parent
        anchors.margins: root.drawer ? 0 : root.st.frame_border_width
        z: 1000
        st: root.st
        progress: root.open_progress
        running: root.open_running
        source_item: root.content_view
        border_width: root.border_width
        rises: root.open_rises
        // How far the effect's area sits inside the frame's inner edge; each inner corner radius shrinks by the same step.
        readonly property real step: Math.max(0, root.open_inset - (root.drawer ? 0 : root.st.frame_border_width))
        inset: step
        top_left_radius: Math.max(0, root.inner_top_left_radius - step)
        top_right_radius: Math.max(0, root.inner_top_right_radius - step)
        bottom_left_radius: Math.max(0, root.inner_bottom_left_radius - step)
        bottom_right_radius: Math.max(0, root.inner_bottom_right_radius - step)
        frame_outline: root.open_outline
        border_outline: root.open_border_outline
        edge_outline: root.open_edge_outline
    }
}
