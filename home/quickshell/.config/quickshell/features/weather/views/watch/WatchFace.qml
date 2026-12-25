import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.features.clock
import "../../../../styles/goldeneye/Watch.js" as W

// The pause watch as a dial of `hours_per_turn` hours (12 like a wall clock, or 24) with `top_hour` at the top, numerals at the four
// quarters and a tick for each other hour, around a bezel band that views fill, a pale hand inside the band, and the face for
// readouts. `bezel` children sit at the dial centre and point up, so a view rotates each one to angle_of(hour). A paged view is
// `numbered`: a deeper band with an outer ring for each hour's value, and the hours it shows (`slot_hours`) labelled outside the rim.
Item {
    id: root

    // Hour of day the hand points at; below zero hides it.
    property real hand_hour: -1
    property color hand_color: Style.wk.lit
    property real hand_alpha: 1
    property int hours_per_turn: 12
    property real top_hour: 0
    // Clock hour a page starts at; a notch sits half a slot before it. Below zero hides it.
    property real seam_hour: -1
    property bool numbered: false
    // Radial depth of the bezel band, measured in from the rim. A narrow popup makes a small dial, where the numbered band gives up bar length so the readouts still fit the face.
    readonly property real band: root.numbered ? Math.max(56, Math.min(74, root.bezel_r - 139)) : 30
    // Clock hours labelled outside the rim in place of the quarter numerals and ticks; the hand's hour is lit.
    property var slot_hours: []
    // Depth of the number ring at the band's outer edge.
    readonly property real value_ring: root.numbered ? 23 : 0
    // Shorter on a small numbered face, to stay clear of the readouts.
    readonly property real hand_length: root.numbered ? Math.max(14, Math.min(23, root.face_r - 92)) : 28
    readonly property real bar_base: root.bezel_r - root.band + 2
    readonly property real label_pad: 16
    readonly property real bezel_r: Math.min(root.width, root.height) / 2 - root.label_pad
    readonly property real face_r: root.bezel_r - root.band - 6
    readonly property real cx: root.width / 2
    readonly property real cy: root.height / 2
    default property alias face: face_content.data
    property alias bezel: bezel_layer.data

    function angle_of(hour) {
        const n = root.hours_per_turn;
        return (((hour - root.top_hour) % n + n) % n) / n * 360;
    }

    // Radius a bar ends at for `fraction` of the band's scale; zero still shows a stub.
    function bar_reach(fraction) {
        const stub = 5;
        return root.bar_base + stub + Math.max(0, Math.min(1, fraction)) * (root.bezel_r - root.value_ring - 2 - root.bar_base - stub);
    }

    Rectangle {
        x: root.cx - root.bezel_r
        y: root.cy - root.bezel_r
        width: root.bezel_r * 2
        height: width
        radius: width / 2
        border.width: 2
        border.color: Style.wk.rim
        gradient: Gradient {
            GradientStop { position: 0; color: Style.wk.panel_top }
            GradientStop { position: 1; color: Style.wk.panel_bottom }
        }
    }

    Rectangle {
        x: root.cx - root.face_r - 3
        y: root.cy - root.face_r - 3
        width: (root.face_r + 3) * 2
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: Style.wk.edge
    }

    Rectangle {
        visible: root.value_ring > 0
        x: root.cx - width / 2
        y: root.cy - height / 2
        width: (root.bezel_r - root.value_ring) * 2
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(Style.wk.edge, 0.8)
    }

    function day_name(row, format) {
        return Qt.formatDate(new Date(row.date + "T00:00:00"), format).toUpperCase();
    }

    // A page's span from its first and last rows (with `date` and `hour`): the first day with its date, since forecasts run past a week, and the second day only when the page crosses midnight.
    function span_text(first, last) {
        if (!first || !last) return "";
        const end_day = last.date === first.date ? "" : root.day_name(last, "ddd") + " ";
        return root.day_name(first, "ddd d") + " " + TimeFormat.hour_of(first.hour).toUpperCase() + "\u2013" + end_day + TimeFormat.hour_of(last.hour).toUpperCase();
    }

    function numeral_text(hour) {
        if (root.hours_per_turn === 12) return hour % 12 === 0 ? "12" : String(hour % 12);
        return TimeFormat.hour(new Date(2000, 0, 1, hour));
    }

    component RimLabel: Text {
        property real hour: 0
        readonly property real theta: root.angle_of(hour) * Math.PI / 180
        // Side labels reach out by half their width so "6pm" clears the rim like the top and bottom ones.
        readonly property real reach: root.bezel_r + 8 + Math.abs(Math.sin(theta)) * implicitWidth / 2
        x: root.cx + reach * Math.sin(theta) - width / 2
        y: root.cy - reach * Math.cos(theta) - height / 2
        color: Style.wk.dim
        font.family: W.mono_font
        font.pixelSize: Style.fs(-6)
    }

    Repeater {
        model: root.slot_hours.length ? 0 : 4

        RimLabel {
            required property int index
            hour: (root.top_hour + index * root.hours_per_turn / 4) % 24
            text: root.numeral_text(hour)
        }
    }

    Repeater {
        model: root.slot_hours

        RimLabel {
            required property int modelData
            hour: modelData
            text: TimeFormat.hour_of(modelData)
            color: modelData === root.hand_hour ? Style.wk.lit : Style.wk.dim
        }
    }

    Repeater {
        model: root.slot_hours.length ? 0 : root.hours_per_turn

        Rectangle {
            required property int index
            visible: index % (root.hours_per_turn / 4) !== 0
            x: root.cx - 1
            y: root.cy - root.bezel_r - 7
            width: 2
            height: 5
            color: Style.wk.dim
            transform: Rotation { origin.x: 1; origin.y: root.bezel_r + 7; angle: index / root.hours_per_turn * 360 }
        }
    }

    Item {
        id: bezel_layer
        x: root.cx
        y: root.cy
    }

    Item {
        visible: root.seam_hour >= 0
        x: root.cx
        y: root.cy
        rotation: root.angle_of(root.seam_hour) - 180 / root.hours_per_turn

        Rectangle {
            x: -1
            y: -root.bezel_r
            width: 2
            height: root.band
            color: Style.wk.lit
        }
    }

    Item {
        visible: root.hand_hour >= 0
        x: root.cx
        y: root.cy
        rotation: root.angle_of(root.hand_hour)
        opacity: root.hand_alpha

        Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 2
                strokeColor: Qt.alpha(root.hand_color, 0.85)
                fillColor: Qt.alpha(root.hand_color, 0.22)
                joinStyle: ShapePath.MiterJoin
                startX: 0
                startY: -root.face_r
                PathLine { x: 8; y: -root.face_r + 14 }
                PathLine { x: 8; y: -root.face_r + root.hand_length }
                PathLine { x: -8; y: -root.face_r + root.hand_length }
                PathLine { x: -8; y: -root.face_r + 14 }
                PathLine { x: 0; y: -root.face_r }
            }
        }
    }

    Item {
        id: face_content
        x: root.cx - width / 2
        y: root.cy - height / 2
        width: (root.face_r - 36) * 2
        height: width
    }
}
