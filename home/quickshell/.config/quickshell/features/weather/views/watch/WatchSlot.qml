import QtQuick
import qs.theme
import "../../../../styles/goldeneye/Watch.js" as W

// One hour of a paged dial's bezel, turned to its clock position: a bar on a full-length track with its value on the number ring above it.
// Children draw over the bar.
Item {
    id: root

    required property WatchFace dial
    property real hour: 0
    // False past the forecast's end, where only a stub is drawn.
    property bool filled: false
    property real norm: 0
    property bool at_cursor: false
    property bool is_peak: false
    property color bar_color: Style.wk.lit
    property string value: ""
    // A view that pairs the bar with a second one narrows it and turns it aside.
    property real bar_sweep: 17
    property real bar_angle: 0
    signal clicked

    rotation: root.dial.angle_of(root.hour)

    WatchWedge {
        visible: root.at_cursor
        r0: root.dial.bar_base - 1
        r1: root.dial.bezel_r - 2
        sweep: 27
        color: Qt.alpha(Style.wk.lit, 0.2)
    }

    WatchWedge {
        r0: root.dial.bar_base
        r1: root.filled ? root.dial.bar_reach(1) : root.dial.bar_reach(0)
        sweep: 17
        color: root.filled ? Qt.alpha(Style.wk.lit, 0.055) : Style.wk.bar_off
    }

    WatchWedge {
        visible: root.filled
        r0: root.dial.bar_base
        r1: root.dial.bar_reach(root.norm)
        sweep: root.bar_sweep
        angle: root.bar_angle
        color: root.at_cursor ? W.white : root.bar_color
        opacity: root.at_cursor ? 1 : 0.55 + 0.45 * root.norm
    }

    WatchWedge {
        visible: root.filled && root.is_peak
        r0: root.dial.bar_reach(root.norm)
        r1: root.dial.bar_reach(root.norm) + 2
        sweep: root.bar_sweep
        angle: root.bar_angle
        color: W.white
    }

    Text {
        visible: root.filled
        x: -width / 2
        y: -(root.dial.bezel_r - root.dial.value_ring / 2) - height / 2
        rotation: -root.rotation
        text: root.value
        color: root.at_cursor || root.is_peak ? W.white : Style.wk.lit
        font.family: W.mono_font
        font.pixelSize: Style.fs(-5)
        font.bold: root.at_cursor || root.is_peak
    }

    MouseArea {
        x: -28
        y: -root.dial.bezel_r
        width: 56
        height: root.dial.band
        enabled: root.filled
        onClicked: root.clicked()
    }
}
