import QtQuick

// One soft visor-blue band sweeps the body once. A cover in the frame colour fades out behind it, so the content
// shows through a feathered edge with no hard line. It runs the way the panel opens: down from a top bar, up for a
// panel that rises from a bottom bar. Two gradient Rectangles, no shader: each is the full area (so the corner radii
// clip it) with stops placed on the band's knees, clamped into the area.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the cover and the band take them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover and band are plain gradients and read no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the band travels up.
    property bool rises: false
    // Part of the host contract (an octagon frame's corner cut and square corners); this effect does not read them.
    property real cut: 0
    property var square: null

    // OutCubic of the host's linear progress, as in the mock.
    readonly property real eased: 1 - Math.pow(1 - root.progress, 3)
    // Lengths along the travel: the feather is 16 percent of the body, at least 1 px so no division sees zero.
    readonly property real span: Math.max(1, area.height)
    readonly property real feather: Math.max(1, root.span * 0.16)
    // The feathered edge: fully covered from here down the travel, clear one feather above it. It starts at the top
    // edge and ends one feather past the bottom, so at progress 0 the whole body is covered and at 1 none is.
    readonly property real edge: root.eased * (root.span + root.feather)
    readonly property real peak: 0.34 * (1 - root.progress * root.progress)
    readonly property color cover_color: root.st ? root.st.frame_color : "black"
    readonly property color band_color: !root.st ? "white" : root.st.accent_color.a > 0 ? root.st.accent_color : root.st.frame_border_color.a > 0 ? root.st.frame_border_color : "white"
    readonly property color band_light: Qt.tint(root.band_color, Qt.rgba(1, 1, 1, 0.45))
    // The band lies from 0.7 feathers above the edge to 6 px below it, brightest near its leading side.
    readonly property real band_top: root.edge - root.feather * 0.7
    readonly property real band_len: root.feather * 0.7 + 6

    // Alpha of the cover at distance d along the travel: clear one feather above the edge, whole at it.
    function cover_alpha(d) {
        return Math.max(0, Math.min(1, (d - (root.edge - root.feather)) / root.feather));
    }

    // The band's colour at distance d: transparent at its ends, the band colour at 70 percent of its length and the
    // light one at 88 percent, linear between, as the mock's gradient stops.
    function band_at(d) {
        const u = (d - root.band_top) / root.band_len;
        const c = root.band_color, l = root.band_light;
        const blend = (a, b, k) => Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
        const clear = Qt.rgba(c.r, c.g, c.b, 0);
        const lit = Qt.rgba(c.r, c.g, c.b, root.peak);
        const brightest = Qt.rgba(l.r, l.g, l.b, Math.min(1, root.peak * 1.5));
        if (u <= 0 || u >= 1) return clear;
        if (u < 0.7) return blend(clear, lit, u / 0.7);
        if (u < 0.88) return blend(lit, brightest, (u - 0.7) / 0.18);
        return blend(brightest, Qt.rgba(l.r, l.g, l.b, 0), (u - 0.88) / 0.12);
    }

    // Stop position for distance d, clamped into the area.
    function at(d) {
        return Math.max(0, Math.min(1, d / root.span));
    }

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        Rectangle {
            anchors.fill: parent
            visible: root.progress < 1
            // Mirrored for a rising panel, so the travel runs bottom to top and the radii swap sides with it.
            transform: Scale { yScale: root.rises ? -1 : 1; origin.y: area.height / 2 }
            topLeftRadius: root.rises ? root.bottom_left_radius : root.top_left_radius
            topRightRadius: root.rises ? root.bottom_right_radius : root.top_right_radius
            bottomLeftRadius: root.rises ? root.top_left_radius : root.bottom_left_radius
            bottomRightRadius: root.rises ? root.top_right_radius : root.bottom_right_radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(root.cover_color.r, root.cover_color.g, root.cover_color.b, root.cover_alpha(0) * root.cover_color.a) }
                GradientStop { position: root.at(root.edge - root.feather); color: Qt.rgba(root.cover_color.r, root.cover_color.g, root.cover_color.b, root.cover_alpha(root.at(root.edge - root.feather) * root.span) * root.cover_color.a) }
                GradientStop { position: root.at(root.edge); color: Qt.rgba(root.cover_color.r, root.cover_color.g, root.cover_color.b, root.cover_alpha(root.at(root.edge) * root.span) * root.cover_color.a) }
                GradientStop { position: 1; color: Qt.rgba(root.cover_color.r, root.cover_color.g, root.cover_color.b, root.cover_alpha(root.span) * root.cover_color.a) }
            }
        }

        Rectangle {
            anchors.fill: parent
            visible: root.progress < 1
            transform: Scale { yScale: root.rises ? -1 : 1; origin.y: area.height / 2 }
            topLeftRadius: root.rises ? root.bottom_left_radius : root.top_left_radius
            topRightRadius: root.rises ? root.bottom_right_radius : root.top_right_radius
            bottomLeftRadius: root.rises ? root.top_left_radius : root.bottom_left_radius
            bottomRightRadius: root.rises ? root.top_right_radius : root.bottom_right_radius
            gradient: Gradient {
                GradientStop { position: 0; color: root.band_at(0) }
                GradientStop { position: root.at(root.band_top); color: root.band_at(root.at(root.band_top) * root.span) }
                GradientStop { position: root.at(root.band_top + root.band_len * 0.7); color: root.band_at(root.at(root.band_top + root.band_len * 0.7) * root.span) }
                GradientStop { position: root.at(root.band_top + root.band_len * 0.88); color: root.band_at(root.at(root.band_top + root.band_len * 0.88) * root.span) }
                GradientStop { position: root.at(root.band_top + root.band_len); color: root.band_at(root.at(root.band_top + root.band_len) * root.span) }
                GradientStop { position: 1; color: root.band_at(root.span) }
            }
        }
    }
}
