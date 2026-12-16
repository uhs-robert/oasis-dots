import QtQuick
import "../PanelCuts.js" as Cuts

// The frame opens empty and the rows print top to bottom like command output. Each row is covered in the frame colour
// and wipes in from the left only up to its own last ink (plus 3 px), so a short line is done early and an empty row
// is left alone. One block cursor rides the print head and fades at the end. A rising panel prints from the bottom up.
// Three shader passes (the .frag files named below) find the ink, rank the inked rows and paint the covers and the
// cursor; no QML item moves while it plays. The stagger and the cursor spread over the inked rows only.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; CornerMask masks the layers to them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // An octagon frame's corner cut inside `inset` (negative when the inset is deeper than the cut) and the corners that stay square (PanelCuts.js).
    property real cut: 0
    property var square: Cuts.none
    // What draws the frame's content on screen; the ink pass reads it and does not hide it.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the rows print from the bottom up.
    property bool rises: false

    // The motion's own 290 ms, as fractions of it: row starts spread over the stagger, each row wipes for row_span, the cursor fades last.
    readonly property real stagger: 150 / 290
    readonly property real row_span: 110 / 290
    readonly property real fade_start: 265 / 290

    // A row is one terminal line tall; the cursor is a little shorter so it sits inside the line.
    readonly property real row_h: 18
    readonly property real cursor_w: 8
    readonly property real cursor_h: root.row_h - 3
    // print_plan.frag walks at most this many rows; the rows below that reuse the last played row's cover.
    readonly property int max_rows: 128
    readonly property int rows: Math.max(0, Math.min(root.max_rows, Math.ceil(area.height / root.row_h)))
    // The intermediate textures are never empty, so an area with no rows still builds valid sources.
    readonly property int tex_rows: Math.max(1, root.rows)

    // The wipe stays past the last ink by this many pixels, as in the mock.
    readonly property real ink_margin: 3

    // Where the area inside `inset` lies in the content layer, so the ink rows line up with what is on screen.
    readonly property rect crop: root.source_item === null || area.width <= 0 ? Qt.rect(0, 0, 1, 1) : area.mapToItem(root.source_item, 0, 0, area.width, area.height)

    readonly property color cursor_color: root.st ? root.st.accent_color : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    // Qt.color is not premultiplied, the shader blends premultiplied.
    function premult(c) {
        return Qt.vector4d(c.r * c.a, c.g * c.a, c.b * c.a, c.a);
    }

    visible: root.source_item !== null

    // Pass 1: each row's last ink x, one texel per row, read live so content that arrives mid-open is caught.
    ShaderEffectSource {
        id: picture
        sourceItem: root.source_item
        sourceRect: root.crop
        live: true
        visible: false
    }

    ShaderEffect {
        id: ink
        width: 1
        height: root.tex_rows
        blending: false
        property variant source: picture
        property real rows: root.tex_rows
        property real row_h: root.row_h
        property size size: Qt.size(Math.max(1, area.width), Math.max(1, area.height))
        fragmentShader: Qt.resolvedUrl("print_ink.frag.qsb")
    }

    ShaderEffectSource {
        id: ink_texture
        sourceItem: ink
        hideSource: true
        live: true
        smooth: false
        visible: false
    }

    // Pass 2: print order of the inked rows and the cursor's place.
    ShaderEffect {
        id: plan
        width: 1
        height: root.tex_rows + 2
        blending: false
        property variant ink: ink_texture
        property real rows: root.tex_rows
        property real row_h: root.row_h
        property real progress: root.progress
        property real stagger: root.stagger
        property real row_span: root.row_span
        property real rises: root.rises ? 1 : 0
        property real margin: root.ink_margin
        fragmentShader: Qt.resolvedUrl("print_plan.frag.qsb")
    }

    ShaderEffectSource {
        id: plan_texture
        sourceItem: plan
        hideSource: true
        live: true
        smooth: false
        visible: false
    }

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    CornerMask {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        top_left_radius: root.top_left_radius
        top_right_radius: root.top_right_radius
        bottom_left_radius: root.bottom_left_radius
        bottom_right_radius: root.bottom_right_radius
        cut: root.cut
        square: root.square

        // Pass 3: the covers and the cursor.
        ShaderEffect {
            anchors.fill: parent
            visible: root.rows > 0
            property variant plan: plan_texture
            property real rows: root.tex_rows
            property real row_h: root.row_h
            property real progress: root.progress
            property real stagger: root.stagger
            property real row_span: root.row_span
            property real fade_start: root.fade_start
            property real cursor_w: root.cursor_w
            property real cursor_h: root.cursor_h
            property size size: Qt.size(Math.max(1, width), Math.max(1, height))
            property vector4d cover_color: root.premult(root.cover_color)
            property vector4d cursor_color: root.premult(root.cursor_color)
            fragmentShader: Qt.resolvedUrl("print_cover.frag.qsb")
        }
    }
}
