import QtQuick
import QtQuick.Effects

// One soft diagonal band of light that crosses the panel once, left to right, and fades at both edges. It only lays
// light over the content, so the text stays readable and the frame decor outside the clip is never touched.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radius of the area inside `inset`; the band is masked to it so it never lights a rounded outside corner.
    property real radius: 0
    // Part of the host contract; the band is a plain gradient and reads no picture.
    property Item source_item: null

    // InOutCubic of the host's linear progress: slow, fast, slow.
    readonly property real eased: root.progress < 0.5 ? 4 * root.progress * root.progress * root.progress : 1 - Math.pow(-2 * root.progress + 2, 3) / 2
    readonly property real band_width: root.width * 0.38
    readonly property real tilt: 20
    readonly property real band_height: root.height * 1.6
    // Half the width of the tilted band's bounding box, so it starts and ends fully outside the clip.
    readonly property real reach: (root.band_width * Math.cos(root.tilt * Math.PI / 180) + root.band_height * Math.sin(root.tilt * Math.PI / 180)) / 2
    readonly property color light: root.st ? root.st.frame_border_color : "white"

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        Item {
            id: band_layer
            anchors.fill: parent
            clip: true
            layer.enabled: root.radius > 0
            visible: root.radius <= 0

            Rectangle {
                // Tall enough that the tilted ends stay outside the clip.
                width: root.band_width
                height: root.band_height
                x: -root.reach - root.band_width / 2 + (area.width + 2 * root.reach) * root.eased
                y: (area.height - height) / 2
                rotation: root.tilt
                antialiasing: true
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(root.light.r, root.light.g, root.light.b, 0) }
                    GradientStop { position: 0.5; color: Qt.rgba(root.light.r, root.light.g, root.light.b, 0.13) }
                    GradientStop { position: 1; color: Qt.rgba(root.light.r, root.light.g, root.light.b, 0) }
                }
            }
        }

        Rectangle {
            id: shape
            anchors.fill: parent
            radius: root.radius
            visible: false
            layer.enabled: root.radius > 0
        }

        MultiEffect {
            anchors.fill: parent
            visible: root.radius > 0
            source: band_layer
            maskEnabled: true
            maskSource: shape
            autoPaddingEnabled: false
        }
    }
}
