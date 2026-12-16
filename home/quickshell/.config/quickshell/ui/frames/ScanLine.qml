import QtQuick
import qs.core
import qs.theme

// A 1px line that sweeps along one edge of its parent area while an item runs (Reticle's scan_line token). Fill the
// area whose edge it marks. The line exists only while it runs: the loader drops it, and its loop with it, the
// moment the token, the item, the item's visibility or AC power ends, so a stopped scan leaves no frozen line.
Item {
    id: root

    // "bottom" sweeps left to right along the bottom edge, "left" sweeps up the left edge.
    property string edge: "bottom"
    property bool active: false
    property color color: Style.scan_color

    readonly property bool running: Style.scan_line && root.active && root.visible && PowerSource.on_ac
    readonly property bool along_x: root.edge !== "left"

    // A mock draws past the edge (the lock-on brackets close in from outside), so only the current sweep clips.
    clip: LoadingMock.mode === "current"

    Loader {
        anchors.fill: parent
        active: root.running && LoadingMock.mode !== "current"
        source: LoadingMock.mode === "lockon" ? "LockOnMock.qml" : LoadingMock.mode === "trace" ? "TraceMock.qml" : LoadingMock.mode === "ranging" ? "RangingMock.qml" : ""
        onLoaded: if (item.edge !== undefined) item.edge = Qt.binding(() => root.edge)
    }

    Loader {
        anchors.fill: parent
        active: root.running && LoadingMock.mode === "current"

        // An Item holds the line: a Loader resizes a loaded Rectangle to its own size, which would override the 1px width.
        sourceComponent: Item {
            id: sweep

            readonly property real span: root.along_x ? root.width : root.height
            readonly property real seg: Math.max(1, Math.round(sweep.span * Style.scan_length))
            // 0 to 1 is the whole travel: in at one end, out at the other, no pause between passes.
            property real pos

            Rectangle {
                // The bright end leads: right on the bottom edge, up on the left edge.
                gradient: Gradient {
                    orientation: root.along_x ? Gradient.Horizontal : Gradient.Vertical
                    GradientStop { position: 0; color: root.along_x ? "transparent" : root.color }
                    GradientStop { position: 1; color: root.along_x ? root.color : "transparent" }
                }
                x: root.along_x ? -sweep.seg + sweep.pos * (sweep.span + sweep.seg) : 0
                y: root.along_x ? root.height - 1 : root.height - sweep.pos * (sweep.span + sweep.seg)
                width: root.along_x ? sweep.seg : 1
                height: root.along_x ? 1 : sweep.seg
            }

            NumberAnimation on pos {
                from: 0
                to: 1
                duration: Style.scan_ms
                loops: Animation.Infinite
            }
        }
    }
}
