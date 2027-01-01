pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import qs.ui.gauges
import qs.ui.grid
import "KeeptabsFormat.js" as Fmt

// The Job console Agents tab: a count per state, then the sessions under a section rule per state, each on two fixed
// lines. Inputs and callbacks are the contract in AgentsView.qml.
Item {
    id: root

    property var sessions: []
    property int selected: 0
    property int pick_exit: 0
    property var st: Style
    property var on_select: function (i) {}
    property var on_activate: function (id) {}
    property bool draws_footer: false

    readonly property int wanted_width: 440
    readonly property int wanted_height: Style.px(480)
    readonly property var counts: Fmt.state_counts(root.sessions)
    // Shared by the count strip and the section rules. Not Fmt.state_color: its done is pal.ok and its running the
    // text color, and these follow GoldenEye's status board.
    readonly property var group_colors: ({ waiting: Style.pal.error, done: Style.pal.bright_green, running: Style.pal.info, idle: root.st.text_fg })

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property int percent_width: Style.px(36)

    function ensure_visible(i) {
        session_list.positionViewAtIndex(i, ListView.Contain);
    }

    Row {
        id: tally
        anchors.left: parent.left
        anchors.right: parent.right
        height: Style.px(54)
        spacing: 6

        Repeater {
            // The states rather than `counts`, so a refresh keeps the cells.
            model: Object.keys(Fmt.state_counts([]))

            GridTile {
                id: cell
                required property string modelData
                readonly property int count: root.counts[cell.modelData]
                readonly property bool alerting: cell.modelData === "waiting" && cell.count > 0
                readonly property color tone: cell.count > 0 ? root.group_colors[cell.modelData] : root.st.text_muted

                width: (tally.width - tally.spacing * 3) / 4
                height: tally.height
                kind: "reading"
                line_color: cell.count > 0 ? cell.tone : cell.base_line
                opacity: cell.count > 0 ? 1 : 0.6

                Rectangle {
                    visible: cell.alerting
                    anchors.fill: parent
                    anchors.margins: cell.line
                    radius: cell.radius
                    color: Qt.alpha(cell.tone, 0.12)
                }

                Column {
                    anchors.centerIn: parent

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: cell.count
                        color: cell.tone
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(8)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Fmt.group_label(cell.modelData)
                        color: cell.tone
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-4)
                    }
                }
            }
        }
    }

    Text {
        anchors.centerIn: session_list
        visible: root.sessions.length === 0
        text: root.pick_exit === 0 ? "NO AGENT SESSIONS" : root.pick_exit === 127 ? "KEEPTABS-PICK NOT AVAILABLE" : "KEEPTABS-PICK FAILED"
        color: root.pick_exit === 0 ? root.st.text_muted : Style.pal.error
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
    }

    ListView {
        id: session_list
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: tally.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: 6
        visible: root.sessions.length > 0
        clip: true
        spacing: 2
        model: root.sessions
        currentIndex: root.selected

        // The rule is part of its group's first delegate, so scrolling to that row shows the rule too.
        delegate: Column {
            id: entry
            required property var modelData
            required property int index
            readonly property var rule: Fmt.rule_for(root.sessions, entry.index)

            width: session_list.width

            Item {
                visible: entry.rule !== null
                width: parent.width
                height: Style.px(30)

                MenuSection {
                    anchors.verticalCenter: parent.verticalCenter
                    label: entry.rule ? entry.rule.label : ""
                    fg_override: entry.rule ? root.group_colors[entry.rule.group] : "transparent"
                }
            }

            MenuRow {
                id: session_row
                readonly property var session: entry.modelData
                readonly property bool has_context: session_row.session.context_pct !== null && session_row.session.context_pct !== undefined
                readonly property color level: session_row.has_context ? Fmt.context_bar_color(session_row.session.context_pct, root.colors) : root.st.text_muted

                width: parent.width
                height: Style.px(46)
                selected: entry.index === root.selected

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 6 + session_row.inset
                    anchors.rightMargin: 6 + session_row.key_space
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        RowLabel {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            label: session_row.session.title || "Untitled"
                            color: session_row.fg(Fmt.group_of(session_row.session.state) === "idle" ? root.st.text_dim : root.st.text_fg)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }

                        Meter {
                            Layout.preferredWidth: Style.px(80)
                            implicitHeight: Style.px(9)
                            segment_count: 10
                            value: session_row.has_context ? session_row.session.context_pct / 100 : 0
                            on_color: session_row.has_context ? session_row.level : root.st.meter_on
                            on_selection: session_row.selected
                        }

                        Text {
                            Layout.preferredWidth: root.percent_width
                            horizontalAlignment: Text.AlignRight
                            text: session_row.has_context ? session_row.session.context_pct + "%" : "--"
                            color: session_row.fg(session_row.level)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        RowLabel {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            label: [session_row.session.project, session_row.session.agent || "claude", session_row.session.where].filter(x => x).join(" · ")
                            color: session_row.fg(root.st.text_dim)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        Text {
                            text: session_row.has_context ? Fmt.fmt_tokens(session_row.session.context_used) + "/" + Fmt.fmt_tokens(session_row.session.context_window) : "--"
                            color: session_row.fg(root.st.text_muted)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        Text {
                            Layout.preferredWidth: root.percent_width
                            horizontalAlignment: Text.AlignRight
                            text: Fmt.age(session_row.session.since)
                            color: session_row.fg(root.st.text_dim)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.on_select(entry.index);
                        root.on_activate(session_row.session.id);
                    }
                }
            }
        }
    }
}
