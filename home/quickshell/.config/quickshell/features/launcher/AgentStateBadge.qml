import QtQuick
import qs.theme
import "AgentSessions.js" as AgentSessions

// An agent session's state as a small pill, for its card and its list row (AgentSessions.badge_style). Reticle drops the
// pill for the state word alone, in spaced caps in the state's tone.
Rectangle {
    id: root

    property string run_state: ""
    property color dim_ink: Style.text_dim
    readonly property var look: AgentSessions.badge_style(root.run_state)
    readonly property bool reticle: Style.popup_layout === "reticle"
    readonly property color tone: root.look.tone === "primary" ? Theme.theme_primary : root.look.tone === "ok" ? Theme.ok : root.look.tone === "warning" ? Theme.warning : root.dim_ink

    visible: root.run_state !== ""
    width: badge_text.implicitWidth + (root.reticle ? 0 : 12)
    height: badge_text.implicitHeight + (root.reticle ? 0 : 4)
    radius: root.reticle ? 0 : height / 2
    color: root.reticle ? "transparent" : root.look.filled ? root.tone : Qt.alpha(root.tone, 0.14)
    border.width: root.look.filled || root.reticle ? 0 : 1
    border.color: Qt.alpha(root.tone, 0.6)

    Text {
        id: badge_text
        anchors.centerIn: parent
        text: root.run_state.toUpperCase()
        color: root.look.filled && !root.reticle ? Theme.bg_crust : root.tone
        font.family: root.reticle ? Style.number_font : Style.font_family
        font.pixelSize: Style.fs(-5)
        font.bold: !root.reticle
        font.letterSpacing: root.reticle ? 2 : 0
    }
}
