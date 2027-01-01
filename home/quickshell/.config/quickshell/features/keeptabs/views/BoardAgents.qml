pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.styles.goldeneye as Watch
import qs.styles.goldeneye.widgets as Goldeneye
import qs.theme
import qs.ui.frames
import "../../../styles/goldeneye/Watch.js" as W
import "BoardState.js" as Board
import "KeeptabsFormat.js" as Fmt

// GoldenEye's status board: a tally of the four states, every session as one table line under its state's heading,
// and the picked one in full below. Inputs and callbacks are the AgentsView contract.
Item {
    id: root

    property var sessions: []
    property int selected: 0
    property int pick_exit: 0
    property var st: Style
    property var on_select: function (i) {}
    property var on_activate: function (id) {}
    property bool draws_footer: false

    // GoldenEye's own popup frame already draws the panel; a borrowed layout draws it here.
    readonly property real panel_pad: root.st.frame_watch ? 0 : 10
    readonly property real wanted_width: 520 + 2 * root.panel_pad
    readonly property real wanted_height: tally_row.height + list_area.height + detail.height + 2 * 8 + 2 * root.panel_pad

    // Headings are as tall as rows, so every scroll position lands on a whole line.
    readonly property real line_h: Style.px(22)
    readonly property int max_lines: 11
    readonly property var lines: Board.lines(root.sessions)
    readonly property var counts: Fmt.state_counts(root.sessions)
    readonly property bool scrolls: root.lines.length > root.max_lines
    readonly property var current: root.sessions[Math.max(0, Math.min(root.sessions.length - 1, root.selected))]
    readonly property var state_colors: ({ waiting: Style.pal.error, running: Style.pal.info, done: Style.pal.bright_green, idle: Style.wk.soft })

    // A borrowed style's selection color can be too bright for the board's text.
    readonly property color picked_fill: root.st.frame_watch ? Style.selection_bg : Qt.alpha(Style.wk.mid, 0.22)

    // A group's first session brings its heading into view too.
    function ensure_visible(i) {
        const at = root.lines.findIndex(l => l.index === i);
        if (at < 0) return;
        if (root.lines[at - 1].head) board.positionViewAtIndex(at - 1, ListView.Contain);
        board.positionViewAtIndex(at, ListView.Contain);
    }

    // Also covers the popup reopening on the first session with the list still scrolled.
    onSelectedChanged: root.ensure_visible(root.selected)

    component MonoText: Text {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: W.mono_font
        font.pixelSize: root.st.fs(-4)
    }

    Watch.PanelShape {
        anchors.fill: parent
        visible: !root.st.frame_watch
        cut: 12
        notches: false
        top_color: Style.wk.panel_top
        bottom_color: Style.wk.panel_bottom
        edge: Style.wk.edge
    }

    Row {
        id: tally_row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.panel_pad
        height: Style.px(58)

        Repeater {
            model: Board.order

            Item {
                id: cell
                required property string modelData
                required property int index
                readonly property int n: root.counts[cell.modelData]

                width: tally_row.width / Board.order.length
                height: tally_row.height

                Goldeneye.TallyCell {
                    anchors.fill: parent
                    anchors.leftMargin: cell.index === 0 ? 0 : 3
                    anchors.rightMargin: cell.index === Board.order.length - 1 ? 0 : 3
                    st: root.st
                    count: cell.n
                    label: Board.words[cell.modelData]
                    tone: cell.n > 0 ? root.state_colors[cell.modelData] : Style.wk.dim
                    alarmed: cell.modelData === "waiting" && cell.n > 0
                }
            }
        }
    }

    Item {
        id: list_area
        anchors.left: tally_row.left
        anchors.right: tally_row.right
        anchors.top: tally_row.bottom
        anchors.topMargin: 8
        height: root.line_h * (root.sessions.length === 0 ? 3 : Math.min(root.max_lines, root.lines.length))

        MonoText {
            anchors.centerIn: parent
            visible: root.sessions.length === 0
            text: (root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed").toUpperCase()
            color: root.pick_exit === 0 ? Style.wk.soft : Style.pal.error
            font.pixelSize: root.st.fs(-1)
            font.letterSpacing: 1
        }

        ListView {
            id: board
            anchors.fill: parent
            anchors.rightMargin: root.scrolls ? 7 : 0
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.lines
            // No current item: the view would otherwise scroll to it on its own, over ensure_visible.
            currentIndex: -1
            onMovementEnded: board.contentY = board.originY + Math.round((board.contentY - board.originY) / root.line_h) * root.line_h

            delegate: Item {
                id: line
                required property var modelData
                readonly property bool is_head: line.modelData.head
                // A heading on the last visible line would sit alone, its sessions below the fold.
                readonly property bool stranded: line.is_head && line.y + 2 * root.line_h > board.contentY + board.height + 0.5
                readonly property color state_color: root.state_colors[line.modelData.state]
                readonly property var session: line.is_head ? null : root.sessions[line.modelData.index]
                readonly property bool picked: !line.is_head && line.modelData.index === root.selected
                readonly property bool has_context: !!line.session && typeof line.session.context_pct === "number"
                readonly property bool hot: line.has_context && Fmt.context_hot(line.session.context_pct)

                width: board.width
                height: root.line_h

                RowLayout {
                    visible: line.is_head && !line.stranded
                    anchors.fill: parent
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    anchors.topMargin: 2
                    spacing: 6

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        color: line.state_color
                    }

                    Text {
                        text: Board.words[line.modelData.state]
                        color: line.state_color
                        font.family: W.head_font
                        font.pixelSize: root.st.fs(-6)
                        font.letterSpacing: 2
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.alpha(line.state_color, 0.35)
                    }
                }

                Loader {
                    anchors.fill: parent
                    active: !!line.session
                    sourceComponent: Rectangle {
                        color: line.picked ? root.picked_fill : "transparent"

                        CornerBrackets {
                            anchors.fill: parent
                            visible: line.picked
                            color: Style.text_accent
                            all_corners: true
                            inset: 0
                            arm: 5
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            MonoText {
                                text: String(line.modelData.index + 1).padStart(2, "0")
                                color: Style.wk.dim
                            }

                            MonoText {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 5
                                Layout.minimumWidth: 0
                                text: (line.session.title || "Untitled").toUpperCase()
                                color: !line.picked && line.modelData.state === "idle" ? Style.wk.mid : Style.wk.lit
                                font.pixelSize: root.st.fs(-2)
                            }

                            // The tmux target is how the row's session is found, so a long project gives way to it, down to
                            // about a third of the column, and the target then elides in the middle to keep the window number.
                            Item {
                                id: location
                                Layout.fillWidth: true
                                Layout.preferredWidth: 4
                                Layout.minimumWidth: 0
                                implicitHeight: project_name.implicitHeight
                                clip: true

                                readonly property real project_floor: Math.min(project_name.implicitWidth, location.width * 0.35)

                                MonoText {
                                    id: project_name
                                    width: Math.max(0, Math.min(implicitWidth, location.width - tmux_target.width))
                                    text: (line.session.project || "").toUpperCase()
                                    color: Style.wk.soft
                                }

                                MonoText {
                                    id: tmux_target
                                    anchors.left: project_name.right
                                    width: Math.max(0, Math.min(implicitWidth, location.width - location.project_floor))
                                    elide: Text.ElideMiddle
                                    text: " · " + (line.session.where || "").replace(/^tmux /, "").toUpperCase()
                                    color: Style.wk.soft
                                }
                            }

                            MonoText {
                                Layout.preferredWidth: age_width.advanceWidth
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideNone
                                text: Fmt.age(line.session.since).toUpperCase()
                                color: Style.wk.mid
                            }

                            Goldeneye.PlateMeter {
                                Layout.preferredWidth: Style.px(58)
                                Layout.preferredHeight: Style.px(8)
                                spacing: 2
                                notched: false
                                value: line.has_context ? line.session.context_pct / 100 : 0
                                alert: line.hot
                            }

                            MonoText {
                                Layout.preferredWidth: pct_width.advanceWidth
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideNone
                                text: line.has_context ? line.session.context_pct + "%" : "--"
                                color: line.hot ? Style.pal.error : Style.wk.mid
                                font.pixelSize: root.st.fs(-3)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.on_select(line.modelData.index);
                                root.on_activate(line.session.id);
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.scrolls
            anchors.right: parent.right
            y: parent.height * board.visibleArea.yPosition
            width: 2
            height: parent.height * board.visibleArea.heightRatio
            color: Style.wk.mid
        }
    }

    // The widest age and percent, so their columns line up across rows.
    TextMetrics {
        id: age_width
        text: "59M"
        font.family: W.mono_font
        font.pixelSize: root.st.fs(-4)
    }

    TextMetrics {
        id: pct_width
        text: "100%"
        font.family: W.mono_font
        font.pixelSize: root.st.fs(-3)
    }

    Item {
        id: detail
        anchors.left: tally_row.left
        anchors.right: tally_row.right
        anchors.top: list_area.bottom
        anchors.topMargin: 8
        height: Style.px(58)

        readonly property bool has_context: !!root.current && typeof root.current.context_pct === "number"
        readonly property bool hot: detail.has_context && Fmt.context_hot(root.current.context_pct)

        Goldeneye.CutFrame {
            anchors.fill: parent
            line: !root.current ? Qt.alpha(Style.wk.dim, 0.6) : Fmt.group_of(root.current.state) === "waiting" ? Style.pal.error : Qt.alpha(Style.wk.mid, 0.45)
            dashed: !root.current
        }

        MonoText {
            anchors.centerIn: parent
            visible: !root.current
            text: "NO SESSION SELECTED"
            color: Style.wk.dim
            font.letterSpacing: 2
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            visible: !!root.current
            spacing: 2

            MonoText {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                text: root.current ? (root.current.title || "Untitled").toUpperCase() : ""
                color: Style.wk.lit
                font.pixelSize: root.st.fs(-2)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                MonoText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.current ? [root.current.agent || "claude", root.current.project || "", root.current.where || "", Fmt.age(root.current.since)].join(" · ").toUpperCase() : ""
                    color: Style.wk.soft
                }

                MonoText {
                    text: detail.has_context ? (Fmt.fmt_tokens(root.current.context_used) + " / " + Fmt.fmt_tokens(root.current.context_window)).toUpperCase() + " · " + root.current.context_pct + "%" : "NO CONTEXT DATA"
                    color: detail.hot ? Style.pal.error : Style.wk.mid
                }
            }
        }
    }
}
