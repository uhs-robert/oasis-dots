import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import qs.ui.frames
import qs.styles.reticle.widgets as Reticle
import "KeeptabsFormat.js" as Fmt

// The Reticle Agents tab: a tally of sessions per state over memory-card save rows. Each session is a state box, a
// state word and title, the context percent in large digits and a 20-block gauge. A waiting row takes the warning
// color throughout, a standby (idle) row shows the running icon dimmed. Inputs and callbacks are the contract in
// AgentsView.qml.
Item {
    id: root

    property var sessions: []
    property int selected: 0
    property int pick_exit: 0
    property var st: Style
    property var on_select: function (i) {}
    property var on_activate: function (id) {}
    property bool draws_footer: false
    // The popup's usual Reticle height plus the tally strip, so six rows still fit under it.
    readonly property real wanted_height: Style.px(392) + session_list.anchors.topMargin

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property var state_words: ({ waiting: "AWAITING", done: "COMPLETE", running: "ACTIVE" })
    readonly property var state_icons: ({ waiting: "wait", done: "done", running: "running" })
    readonly property var counts: Fmt.state_counts(root.sessions)

    function tint_of(state) {
        return state === "waiting" ? Style.pal.warning : state === "done" ? Style.pal.ok : state === "running" ? root.st.text_primary : root.st.text_dim;
    }

    function ensure_visible(i) {
        session_list.positionViewAtIndex(i, ListView.Contain);
    }

    Text {
        anchors.centerIn: parent
        visible: root.sessions.length === 0
        text: root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed"
        color: root.pick_exit === 0 ? root.st.text_dim : Style.pal.warning
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
        font.letterSpacing: 2
        font.capitalization: Font.AllUppercase
    }

    RowLayout {
        id: tally
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Style.px(24)
        visible: root.sessions.length > 0
        spacing: 0

        Repeater {
            model: Object.keys(root.counts)

            Item {
                id: cell
                required property string modelData

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                opacity: root.counts[cell.modelData] > 0 ? 1 : 0.35

                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    ReticleStateBox {
                        width: Style.px(22)
                        height: Style.px(22)
                        variant: root.state_icons[cell.modelData] || "running"
                        tint: root.tint_of(cell.modelData)
                        icon_opacity: root.state_icons[cell.modelData] ? 1 : 0.45
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.counts[cell.modelData]
                        color: root.tint_of(cell.modelData)
                        font.family: root.st.number_font
                        font.pixelSize: root.st.fs(1)
                    }
                }
            }
        }
    }

    ListView {
        id: session_list
        anchors.fill: parent
        anchors.topMargin: tally.height + 4
        visible: root.sessions.length > 0
        clip: true
        spacing: 4
        model: root.sessions
        currentIndex: root.selected

        delegate: MenuRow {
            id: save
            required property var modelData
            required property int index
            readonly property bool has_context: save.modelData.context_pct !== null && save.modelData.context_pct !== undefined
            readonly property bool standby: !root.state_icons[save.modelData.state]
            readonly property bool waiting: save.modelData.state === "waiting"
            readonly property color gauge_color: save.waiting ? Style.pal.warning : save.has_context ? Fmt.context_bar_color(save.modelData.context_pct, root.colors) : root.st.text_dim
            readonly property color state_tint: root.tint_of(save.modelData.state)

            width: session_list.width
            height: Style.px(62)
            selected: save.index === root.selected

            ReticleStateBox {
                id: box
                anchors.left: parent.left
                anchors.leftMargin: 6 + save.inset
                anchors.verticalCenter: parent.verticalCenter
                width: Style.px(44)
                height: Style.px(44)
                variant: root.state_icons[save.modelData.state] || "running"
                tint: save.state_tint
                icon_opacity: save.standby ? 0.45 : 1
            }

            ColumnLayout {
                anchors.left: box.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 8 + save.key_space
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.state_words[save.modelData.state] || "STANDBY"
                        color: save.waiting ? save.state_tint : save.fg(save.state_tint)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-4)
                        font.bold: true
                        font.letterSpacing: 2.5
                    }

                    RowLabel {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        label: save.modelData.title || "Untitled"
                        color: save.fg(root.st.text_fg)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-1)
                    }

                    Text {
                        text: save.has_context ? save.modelData.context_pct + "%" : "--"
                        color: save.waiting ? save.gauge_color : save.fg(save.gauge_color)
                        font.family: root.st.number_font
                        font.pixelSize: root.st.fs(3)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLabel {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        label: (save.modelData.agent || "claude") + " / " + (save.modelData.project || "") + " / " + (save.modelData.where || "") + " / " + Fmt.age(save.modelData.since)
                        color: save.fg(root.st.text_muted)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-3)
                    }

                    Text {
                        visible: save.has_context
                        text: Fmt.fmt_tokens(save.modelData.context_used) + "/" + Fmt.fmt_tokens(save.modelData.context_window)
                        color: save.fg(root.st.text_dim)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-4)
                    }
                }

                Reticle.Gauge {
                    Layout.fillWidth: true
                    mode: "blocks"
                    blocks: 20
                    accent: save.gauge_color
                    ink: root.st.text_strong
                    value: save.has_context ? save.modelData.context_pct / 100 : 0
                }
            }

            ScanLine {
                anchors.fill: parent
                edge: "left"
                // The ListView keeps scrolled-out rows visible, so the viewport test is what stops an offscreen loop.
                active: save.modelData.state === "running" && save.y + save.height > session_list.contentY && save.y < session_list.contentY + session_list.height
                // The selected row's left edge is already accent, so its line takes the strong text color.
                color: save.selected ? root.st.text_strong : Style.scan_color
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    root.on_select(save.index);
                    root.on_activate(save.modelData.id);
                }
            }
        }
    }
}
