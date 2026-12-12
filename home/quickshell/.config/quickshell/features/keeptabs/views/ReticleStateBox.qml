import QtQuick
import QtQuick.Shapes
import qs.theme
import "../../../styles/IconSets.js" as IconSets

// A bordered square holding one Reticle KeepTabs vector (running, wait or done) in `tint`.
// It reads the "reticle" set by name, not Style.bar_icon_set as BarIcon does, so a style that borrows the reticle
// layout still draws these icons instead of falling back to a font glyph.
Item {
    id: root

    property string variant: "running"
    property color tint: Theme.theme_primary
    // Dims the icon only, for a row that is not doing anything.
    property real icon_opacity: 1

    readonly property var vector: IconSets.vector("reticle", "keeptabs", root.variant)
    readonly property real unit: root.height * 0.5 / 24

    implicitWidth: Style.px(44)
    implicitHeight: Style.px(44)

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.tint, 0.1)
        border.width: 1
        border.color: Qt.alpha(root.tint, root.icon_opacity)
    }

    Shape {
        anchors.centerIn: parent
        width: root.vector ? root.vector.w * root.unit : 0
        height: root.vector ? root.vector.h * root.unit : 0
        opacity: root.icon_opacity
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.tint
            strokeColor: "transparent"
            fillRule: ShapePath.WindingFill
            scale: Qt.size(root.unit, root.unit)
            PathSvg { path: root.vector && root.vector.accent ? root.vector.accent : "" }
        }
    }
}
