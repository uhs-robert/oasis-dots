import QtQuick
import qs.theme
import "AgentSessions.js" as AgentSessions

// An agent session's state as a small pill, for its card and its list row (AgentSessions.badge_style). Reticle drops the
// pill for the state word alone, in spaced caps in the state's tone.
Rectangle {
    id: root

    property string run_state: ""
    readonly property var look: AgentSessions.badge_style(root.run_state)
    readonly property bool peak: Style.popup_layout === "reticle"
    readonly property color tone: root.look.tone === "primary" ? Theme.theme_primary : root.look.tone === "ok" ? Theme.ok : root.look.tone === "warning" ? Theme.warning : Style.text_dim

    visible: root.run_state !== ""
    width: badge_text.implicitWidth + (root.peak ? 0 : 12)
    height: badge_text.implicitHeight + (root.peak ? 0 : 4)
    radius: root.peak ? 0 : height / 2
    color: root.peak ? "transparent" : root.look.filled ? root.tone : Qt.alpha(root.tone, 0.14)
    border.width: root.look.filled || root.peak ? 0 : 1
    border.color: Qt.alpha(root.tone, 0.6)

    Text {
        id: badge_text
        anchors.centerIn: parent
        text: root.run_state.toUpperCase()
        color: root.look.filled && !root.peak ? Theme.bg_crust : root.tone
        font.family: root.peak ? Style.number_font : Style.font_family
        font.pixelSize: Style.fs(-5)
        font.bold: !root.peak
        font.letterSpacing: root.peak ? 2 : 0
    }
}
