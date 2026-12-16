import QtQuick
import QtQuick.Shapes
import "../PanelCuts.js" as Cuts

// Oasis's open effect, a heat shimmer: the panel content rides one slow sideways wave that relaxes to still while it
// fades up, and a faint sand glow sinks off the far end (shimmer.frag). The picture is the frame's content view, cropped
// to the area inside `inset`; strips the wave pushes out of it are left empty. One shader pass and one gradient, no clock of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The host's per-corner radii of the area inside `inset`. The picture is the frame's own content, which the frame
    // already clips, so only the glow reads them, to stay inside a rounded corner.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // What draws the frame's content on screen; the host passes it in. The source is hidden while this effect runs.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the glow gathers at the top, the end away from the bar.
    property bool rises: false
    // Optional host properties, declared only here. `slant_frame`: the frame is Oasis's SlantFrame (flat top, bottom corners
    // cut at the slant). `cut`: the corner cut of a drawer or octagon frame inside `inset`, 0 for none. `square`: the corners
    // that touch the bar and stay whole. The glow stays inside whichever outline they give.
    property bool slant_frame: false
    property real cut: 0
    property var square: Cuts.none

    // Squared ease: the wave is at full swing at progress 0 and exactly still at 1.
    readonly property real calm: (1 - root.progress) * (1 - root.progress)
    readonly property color glow_color: root.st && root.st.text_accent !== undefined ? root.st.text_accent : "#F0DC82"
    readonly property real glow_alpha: 0.12 * root.calm
    // Where the area inside `inset` lies in the content layer, so the crop lines up with the settled picture.
    readonly property rect crop: root.source_item === null || area.width <= 0 ? Qt.rect(0, 0, 1, 1) : area.mapToItem(root.source_item, 0, 0, area.width, area.height)

    readonly property bool cornered: root.cut > 0 || root.slant_frame
    // The frame's outline as a point list in the area: the drawer or octagon cut, else the slant foot under a flat top.
    readonly property var outline: {
        const w = Math.max(1, area.width), h = Math.max(1, area.height), sq = root.square || Cuts.none;
        if (root.cut > 0) return Cuts.octagon(w, h, 0, root.cut, sq).map(p => Qt.point(p[0], p[1]));
        if (!root.slant_frame) return [];
        const pts = [Qt.point(0, 0), Qt.point(w, 0)].concat(Cuts.slant_foot(w, h, 0, sq).reverse().map(p => Qt.point(p[0], p[1])));
        pts.push(pts[0]);
        return pts;
    }

    visible: root.source_item !== null

    // The host is a Loader that exists only while the effect plays.
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        ShaderEffectSource {
            id: picture
            sourceItem: root.source_item
            sourceRect: root.crop
            hideSource: true
            live: true
        }

        ShaderEffect {
            anchors.fill: parent
            property variant source: picture
            property real amp: 2.5 * root.calm
            // 280 ms at 0.007 rad per ms in the mock.
            property real phase: root.progress * 1.96
            property real alpha: Math.min(1, 0.2 + root.progress * 1.2)
            property size size: Qt.size(Math.max(1, width), Math.max(1, height))
            fragmentShader: Qt.resolvedUrl("shimmer.frag.qsb")
        }

        Rectangle {
            anchors.fill: parent
            visible: !root.cornered
            topLeftRadius: root.top_left_radius
            topRightRadius: root.top_right_radius
            bottomLeftRadius: root.bottom_left_radius
            bottomRightRadius: root.bottom_right_radius
            gradient: Gradient {
                // Full at the far end, gone 65 percent of the way along.
                GradientStop { position: 0; color: root.rises ? Qt.alpha(root.glow_color, root.glow_alpha) : Qt.alpha(root.glow_color, 0) }
                GradientStop { position: root.rises ? 0.65 : 0.35; color: Qt.alpha(root.glow_color, 0) }
                GradientStop { position: 1; color: root.rises ? Qt.alpha(root.glow_color, 0) : Qt.alpha(root.glow_color, root.glow_alpha) }
            }
        }

        // The same glow cut to the frame's outline, so it never paints into a cut corner.
        Shape {
            anchors.fill: parent
            visible: root.cornered
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillGradient: LinearGradient {
                    x1: 0
                    y1: root.rises ? area.height * 0.65 : area.height * 0.35
                    x2: 0
                    y2: root.rises ? 0 : area.height
                    GradientStop { position: 0; color: Qt.alpha(root.glow_color, 0) }
                    GradientStop { position: 1; color: Qt.alpha(root.glow_color, root.glow_alpha) }
                }
                PathPolyline { path: root.outline }
            }
        }
    }
}
