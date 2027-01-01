pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.frames
import qs.features.screenshot

// MGS2 scope item reticle for the PS2 picker skin: blue corner brackets around a
// center dot, with a small zero-padded global-X readout above.
Item {
    id: root

    required property string screen_name
    required property point origin
    required property bool target_mode

    property point at: Screenshot.cursor_point
    property bool shown: Screenshot.phase === "select" && Screenshot.cursor_screen === root.screen_name
    readonly property int cx: Math.round(root.at.x)
    readonly property int cy: Math.round(root.at.y)
    // Half-size of the square round the aim that zoom mode magnifies, 0 for none; draw nothing inside it.
    property int clear: 0
    // Zoom grows the brackets round the cleared square.
    readonly property int box_w: root.clear > 0 ? Math.max(44, 2 * (root.clear + 4)) : 44
    readonly property int box_h: root.clear > 0 ? Math.max(30, 2 * (root.clear + 4)) : 30

    function pad4(v) {
        const n = Math.round(v);
        return (n < 0 ? "-" : "") + String(Math.abs(n)).padStart(4, "0");
    }

    visible: Style.picker_skin === "scopeitem" && root.shown && !root.target_mode

    CasedBrackets {
        x: root.cx - root.box_w / 2
        y: root.cy - root.box_h / 2
        width: root.box_w
        height: root.box_h
        ink: Theme.blue
        cased: root.clear > 0
    }

    Rectangle {
        visible: root.clear === 0
        x: root.cx - 2
        y: root.cy - 2
        width: 5
        height: 5
        color: Qt.alpha(Theme.bg_shadow, 0.7)
    }

    Rectangle {
        visible: root.clear === 0
        x: root.cx - 1
        y: root.cy - 1
        width: 3
        height: 3
        color: Theme.fg_strong
    }

    // Zoom's plate: the small text smears over light content without one.
    Rectangle {
        visible: root.clear > 0
        x: readout.x - 4
        y: readout.y - 1
        width: readout.implicitWidth + 8
        height: readout.implicitHeight + 2
        color: Qt.alpha(Theme.bg_shadow, 0.85)
    }

    Text {
        id: readout
        text: "- " + root.pad4(root.origin.x + root.at.x) + " -"
        color: Theme.blue
        font.family: Style.mono_font
        font.pixelSize: Style.fs(-6)
        style: root.clear > 0 ? Text.Normal : Text.Raised
        styleColor: Style.text_shadow
        x: root.cx - readout.implicitWidth / 2
        // Grown brackets can push the readout off the top edge, so there it goes below.
        readonly property int above: root.cy - root.box_h / 2 - readout.implicitHeight - 4
        y: root.clear > 0 && readout.above < 0 ? root.cy + root.box_h / 2 + 4 : readout.above
    }
}
