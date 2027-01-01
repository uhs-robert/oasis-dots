pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.features.clock
import qs.features.keeptabs
import qs.styles.goldeneye as Watch
import qs.styles.goldeneye.widgets as Goldeneye
import qs.theme
import "../../../styles/goldeneye/Watch.js" as W
import "BoardState.js" as Board

// GoldenEye's usage ledger: one block per limit, with a plate bar the width of the board and a marker where the week
// ends at this pace. Inputs as in UsageView.
Item {
    id: root

    property var st: Style
    property bool draws_footer: false

    // GoldenEye's own popup frame already draws the panel; a borrowed layout draws it here.
    readonly property real panel_pad: root.st.frame_watch ? 0 : 10
    readonly property real block_h: Style.px(68)
    readonly property real wanted_height: head.implicitHeight + 10 + Math.max(1, ClaudeUsageState.rows.length) * root.block_h + 2 * root.panel_pad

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

    Text {
        id: head
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.panel_pad
        anchors.leftMargin: root.panel_pad + 2
        anchors.rightMargin: root.panel_pad + 2
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: (ClaudeUsageState.loading ? "Loading…" : ClaudeUsageState.error ? ClaudeUsageState.error : (ClaudeUsageState.updated > 0 ? "Claude usage · updated " + TimeFormat.format(new Date(ClaudeUsageState.updated)) : "Claude usage")).toUpperCase()
        color: ClaudeUsageState.error && !ClaudeUsageState.loading ? Style.pal.error : Style.wk.soft
        font.family: W.head_font
        font.pixelSize: root.st.fs(-5)
        font.letterSpacing: 1
    }

    Item {
        id: body
        anchors.fill: parent
        anchors.margins: root.panel_pad
        anchors.topMargin: root.panel_pad + head.implicitHeight + 10

        MonoText {
            anchors.centerIn: parent
            visible: ClaudeUsageState.rows.length === 0 && !ClaudeUsageState.loading && !ClaudeUsageState.error
            text: "NO USAGE DATA YET"
            color: Style.wk.dim
            font.pixelSize: root.st.fs(-2)
            font.letterSpacing: 2
        }

        Column {
            anchors.fill: parent

            Repeater {
                model: ClaudeUsageState.rows

                Item {
                    id: limit
                    required property var modelData
                    required property int index
                    readonly property var projection: ClaudeUsageState.projection_of(limit.modelData)
                    readonly property bool near: ClaudeUsageState.warnings.some(w => w.label === limit.modelData.label)
                    readonly property string tag: Board.limit_tag(limit.near, limit.modelData.percent)
                    readonly property color pace_ink: limit.projection.over ? Style.pal.warning : Style.wk.lit

                    width: body.width
                    height: root.block_h

                    Rectangle {
                        visible: limit.index > 0
                        width: parent.width
                        height: 1
                        color: Qt.alpha(Style.wk.mid, 0.25)
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 2
                        anchors.rightMargin: 2
                        anchors.topMargin: 7
                        anchors.bottomMargin: 7
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                color: limit.near ? Style.pal.error : Style.wk.mid
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: limit.modelData.label.toUpperCase()
                                color: limit.near ? Style.pal.error : Style.wk.soft
                                font.family: W.head_font
                                font.pixelSize: root.st.fs(-5)
                                font.letterSpacing: 1
                            }

                            MonoText {
                                visible: limit.tag !== ""
                                text: limit.tag
                                color: Style.pal.error
                                font.letterSpacing: 2
                            }

                            Text {
                                text: String(Math.round(limit.modelData.percent))
                                color: limit.near ? Style.pal.error : Style.wk.lit
                                font.family: W.digit_font
                                font.pixelSize: root.st.fs(3)
                            }

                            MonoText {
                                text: "%"
                                color: limit.near ? Style.pal.error : Style.wk.mid
                                font.pixelSize: root.st.fs(-2)
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Style.px(16)

                            Goldeneye.PlateMeter {
                                id: bar
                                width: parent.width
                                height: Style.px(10)
                                count: 30
                                spacing: 2
                                notched: false
                                value: limit.modelData.percent / 100
                                alert: limit.near
                            }

                            // Where the week ends at this pace, pinned to the right end once that is past the limit.
                            Item {
                                visible: limit.projection.shown
                                x: Math.round(Math.min(1, limit.projection.end_percent / 100) * (bar.width - 1))

                                Rectangle {
                                    y: -2
                                    width: 1
                                    height: bar.height + 4
                                    color: limit.pace_ink
                                }

                                Rectangle {
                                    x: -3
                                    y: bar.height + 2
                                    width: 7
                                    height: 2
                                    color: limit.pace_ink
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            MonoText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: limit.modelData.resets !== "" ? ("Resets " + limit.modelData.resets).toUpperCase() : ""
                                color: Style.wk.soft
                            }

                            MonoText {
                                visible: limit.projection.shown
                                text: (limit.projection.over ? "Limit " + limit.projection.when : "Pace ~" + limit.projection.end_percent + "% by " + limit.projection.when).toUpperCase()
                                color: limit.projection.over ? Style.pal.warning : Style.wk.mid
                            }
                        }
                    }
                }
            }
        }

        Goldeneye.ScanStatic {
            anchors.fill: parent
            scanning: ClaudeUsageState.loading
        }
    }
}
