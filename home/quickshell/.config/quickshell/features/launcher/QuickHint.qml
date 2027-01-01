import QtQuick
import qs.theme
import "BrowseLayout.js" as BrowseLayout

// The digit that selects a browse item in NORMAL mode, on the first nine on screen; shown in INSERT too, so it can be
// read ahead.
Rectangle {
    id: root

    property int index: -1
    property var shown: ({ first: 0, end: 0 })
    property bool styled: false
    // Reticle boxes the digit in an outline, like its key caps.
    readonly property bool reticle: Style.popup_layout === "reticle"
    readonly property string digit: BrowseLayout.hint_of(root.index, root.shown)

    visible: root.digit !== ""
    width: Math.max(height, digit_text.implicitWidth + 6)
    height: digit_text.implicitHeight + 2
    radius: root.reticle ? 0 : Style.radius(3)
    // The popup's own fill, so the digit reads over a thumbnail and over tile art alike.
    color: root.reticle ? "transparent" : root.styled ? Style.frame_color : Qt.alpha(Theme.bg_surface, 0.9)
    border.width: root.reticle || root.styled ? 1 : 0
    border.color: Qt.alpha(Style.text_fg, 0.4)

    Text {
        id: digit_text
        anchors.centerIn: parent
        text: root.digit
        color: Style.text_muted
        font.family: root.reticle ? Style.number_font : Style.font_family
        font.pixelSize: Style.fs(-5)
        font.bold: true
    }
}
