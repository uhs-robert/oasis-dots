import QtQuick
import qs.theme
import qs.styles.reticle.widgets as Peak
import "AgentSessions.js" as AgentSessions

// How full an agent session's context is, as tokens ("118k / 200k") and a thin bar coloured by fill
// (AgentSessions.context_tone), for its card and its list row. Hidden for a session without context data. Reticle draws
// the bar as the block gauge at the left, the ok tone in the accent, with the tokens at the right.
Item {
    id: root

    // { pct, used, window } from AgentSessions.parse_context, or null.
    property var context: null
    property real bar_width: Style.px(64)
    property bool fill: false
    readonly property string tone_name: root.context ? AgentSessions.context_tone(root.context.pct) : "ok"
    readonly property bool peak: Style.popup_layout === "reticle"
    readonly property color tone: root.peak && root.tone_name === "ok" ? Style.text_accent : root.tone_name === "error" ? Theme.error : root.tone_name === "warning" ? Theme.warning : Theme.ok

    // A filled card bar has room for fifteen blocks, a list row's for ten. The gauge's smallest cell is 3px with 2px
    // between, so a peak bar never takes less than its blocks need.
    readonly property int blocks: root.fill ? 15 : 10
    readonly property real min_gauge: root.peak ? Style.px(root.blocks * 5) : 0
    // `fill` stretches a peak gauge across the width the caller gives, minus the tokens.
    readonly property real gauge_width: root.peak && root.fill ? Math.max(root.min_gauge, root.width - tokens.implicitWidth - 6) : Math.max(root.bar_width, root.min_gauge)

    visible: !!root.context
    implicitWidth: tokens.implicitWidth + 6 + Math.max(root.bar_width, root.min_gauge)
    implicitHeight: tokens.implicitHeight

    Text {
        id: tokens
        anchors.left: root.peak ? undefined : parent.left
        anchors.right: root.peak ? parent.right : undefined
        anchors.verticalCenter: parent.verticalCenter
        text: root.context ? AgentSessions.context_label(root.context) : ""
        textFormat: Text.PlainText
        color: Style.text_muted
        font.family: Style.mono_font
        font.pixelSize: Style.fs(-5)
    }

    Peak.Gauge {
        visible: root.peak
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.gauge_width
        height: Math.round(Style.px(8))
        mode: "blocks"
        blocks: root.blocks
        value: root.context ? root.context.pct / 100 : 0
        accent: root.tone
        ink: Style.text_fg
    }

    Rectangle {
        id: track
        visible: !root.peak
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: root.bar_width
        height: Style.px(4)
        radius: height / 2
        color: Qt.alpha(root.tone, 0.18)

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root.context ? parent.width * Math.max(0, Math.min(1, root.context.pct / 100)) : 0
            radius: parent.radius
            color: root.tone
        }
    }
}
