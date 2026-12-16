import QtQuick

// The content fades up through a blue haze that hugs the bottom edge while soft motes drift up together and dissolve.
// A cover in the frame colour fades out to bring the content in. Plain Rectangles, no shader: every mote and the
// haze read the one progress value and a fixed seed table, so nothing runs a clock of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the cover and the haze stay inside them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // Part of the host contract; the haze and the motes always rise.
    property bool rises: false
    // Part of the host contract (an octagon frame's corner cut and square corners); this effect does not read them.
    property real cut: 0
    property var square: null

    // OutCubic of the host's linear progress.
    readonly property real eased: 1 - Math.pow(1 - root.progress, 3)
    // The content finishes fading in at 90 percent so the last motes drift over a settled panel.
    readonly property real content_in: 1 - Math.pow(1 - Math.min(root.progress / 0.9, 1), 3)
    // The which-key is short; it gets fewer motes so it does not turn into a swarm.
    readonly property int mote_count: area.height < 300 ? 10 : 22
    readonly property color haze_color: Qt.rgba(90 / 255, 160 / 255, 230 / 255, 0.34)
    readonly property color halo_color: Qt.rgba(130 / 255, 190 / 255, 255 / 255, 0.5)
    readonly property color mote_color: Qt.rgba(225 / 255, 242 / 255, 255 / 255, 0.95)

    // A fixed pseudo-random value in [0, 1) per (index, channel), so a mote's seed is the same on every open.
    function seed(i, channel) {
        let v = (i * 374761393 + channel * 668265263) ^ 0x5bd1e995;
        v = Math.imul(v ^ (v >>> 13), 1274126177);
        return ((v ^ (v >>> 16)) >>> 0) % 1000 / 1000;
    }

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        Rectangle {
            anchors.fill: parent
            color: root.st ? root.st.frame_color : "black"
            opacity: 1 - root.content_in
            topLeftRadius: root.top_left_radius
            topRightRadius: root.top_right_radius
            bottomLeftRadius: root.bottom_left_radius
            bottomRightRadius: root.bottom_right_radius
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: parent.height * 0.7
            opacity: 1 - root.eased
            bottomLeftRadius: root.bottom_left_radius
            bottomRightRadius: root.bottom_right_radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(root.haze_color.r, root.haze_color.g, root.haze_color.b, 0) }
                GradientStop { position: 1; color: root.haze_color }
            }
        }

        Repeater {
            model: root.mote_count

            // A mote starts in the lower 65 percent of the body, waits `delay`, then rises `rise` px on the shared curve.
            Item {
                id: mote
                required property int index
                readonly property real delay: root.seed(index, 3) * 0.3
                readonly property real edge: 12
                readonly property real start_y: Math.min(area.height * (0.35 + 0.65 * root.seed(index, 2)), area.height - edge)
                // The travel stops `edge` short of the top: a floating panel has no clip, and a rectangular clip would cut the rounded corners.
                readonly property real rise: Math.min(60 + root.seed(index, 5) * 110, Math.max(0, start_y - edge))
                readonly property real size: (2 + root.seed(index, 6) * 2.2) * (1 - 0.35 * q)
                readonly property real q: Math.max(0, Math.min(1, (root.progress - delay) / (1 - delay)))
                // Zero at both ends of the run, so a mote never pops in or out.
                readonly property real alpha: Math.sin(Math.PI * q)
                readonly property real rise_q: 1 - Math.pow(1 - q, 3)

                x: 16 + root.seed(index, 1) * Math.max(0, area.width - 32) + Math.sin(q * 4 + delay * 20) * 5
                y: start_y - rise * rise_q
                visible: root.progress > 0 && root.progress < 1

                Rectangle {
                    anchors.centerIn: parent
                    width: mote.size * 5
                    height: width
                    radius: width / 2
                    color: root.halo_color
                    opacity: 0.4 * mote.alpha
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: mote.size
                    height: width
                    rotation: 45
                    color: root.mote_color
                    opacity: mote.alpha
                }
            }
        }
    }
}
