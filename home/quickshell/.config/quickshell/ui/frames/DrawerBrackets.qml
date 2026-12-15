pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "OpenEffects.js" as OpenEffects

// Reticle's lock-on brackets inside a frame drawer, which has no FrameTicks of its own. They sit on the two corners far
// from the bar, follow the drawer's corner profile, and exist only while the lock-on plays. Put inside the drawer's reveal
// clip, the far edge is the growing one, so they ride it as the drawer opens.
Item {
    id: root

    required property var st
    // The bar edge the drawer hangs from: "top", "bottom", "left" or "right".
    property string edge: ""
    // The drawer's { start, end } end kinds; a pocket end gets no bracket (OpenEffects.free_corners).
    property var kinds: null
    // The drawer body's rect in this item's parent, when it is not the parent's own bounds (a side drawer's body runs
    // the other way from its content frame); null fills the parent.
    property var bounds: null
    x: root.bounds ? root.bounds.x : 0
    y: root.bounds ? root.bounds.y : 0
    width: root.bounds ? root.bounds.width : parent.width
    height: root.bounds ? root.bounds.height : parent.height
    // The drawer's corner cut at its free corners, as DrawerGeometry draws it at this depth.
    property real cut: 0
    // The corner profile the cut is drawn in and its pixel stair step, as the drawer's layout fits them.
    property string corner: "chamfer"
    property real step: 1
    // 1 is settled, as StyledFrame.lockon.
    property real lockon: 1

    readonly property real cool: Math.max(0, Math.min(1, root.lockon))
    readonly property real arm_end: 11
    readonly property real arm_start: Math.max(root.arm_end, Math.min(root.width, root.height) * root.st.lockon_arm_start)
    readonly property real arm: root.arm_start + (root.arm_end - root.arm_start) * root.cool
    // The rim's line is 1 px, so 3 px keeps the 1.5 px bracket clear of it.
    readonly property real inset: 3
    readonly property color line_color: Qt.rgba(
        root.st.lockon_color.r + (root.st.text_strong.r - root.st.lockon_color.r) * root.cool,
        root.st.lockon_color.g + (root.st.text_strong.g - root.st.lockon_color.g) * root.cool,
        root.st.lockon_color.b + (root.st.text_strong.b - root.st.lockon_color.b) * root.cool,
        root.st.lockon_color.a + (root.st.text_strong.a - root.st.lockon_color.a) * root.cool)

    // Nothing at rest: the brackets vanish in one step when the lock-on ends.
    visible: root.lockon < 1 && root.st.frame_ticks === "brackets" && root.line_color.a > 0

    Repeater {
        model: OpenEffects.free_corners(root.edge, root.kinds)

        Shape {
            id: corner
            required property var modelData
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 1.5
                strokeColor: root.line_color
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.MiterJoin
                miterLimit: 4
                PathPolyline {
                    path: OpenEffects.bracket_path(corner.modelData, root.width, root.height, root.cut, root.inset, root.arm, root.corner, root.step).map(p => Qt.point(p[0], p[1]))
                }
            }
        }
    }
}
