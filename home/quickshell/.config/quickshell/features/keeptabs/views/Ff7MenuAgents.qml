import QtQuick
import QtQuick.Layouts
import qs.core
import qs.ui.menu
import qs.styles.ff7.widgets as Ff7
import qs.theme
import qs.ui.gauges
import qs.features.popups
import "KeeptabsFormat.js" as Fmt

// The Agents tab as the FF7 main menu: a party window of sessions (LV = time in state, then the context used as
// tokens, bar and percentage). Below it, the Location window describes the selected one and the window where the game shows
// Time and Gil counts the sessions in each state.
// The contract is in AgentsView.qml.
Item {
    id: root

    property var sessions: []
    property int selected: 0
    property int pick_exit: 0
    property var st: Style
    property var on_select: function (i) {}
    property var on_activate: function (id) {}
    property bool draws_footer: false

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property int wanted_width: 440
    // Six rows at the default text size; larger text fits fewer rather than growing the popup further.
    readonly property int visible_rows: 6
    readonly property real min_row_height: Math.max(Style.px(46), Math.ceil(title_metrics.height + stat_metrics.height) + 2)
    readonly property real wanted_height: Math.min(Style.px(440), root.visible_rows * root.min_row_height + 2 * root.pad + root.window_gap + root.bottom_height)
    readonly property var counts: Fmt.state_counts(root.sessions)
    // Large text leaves the Location window too narrow beside the counts, so the counts go under it.
    readonly property bool stacked: count_grid.implicitWidth + 2 * root.pad > root.width * 0.55
    readonly property real location_height: Math.max(Style.px(56), location_column.implicitHeight + 2 * root.pad)
    readonly property real counts_height: count_grid.implicitHeight + 2 * root.pad
    readonly property real bottom_height: root.stacked ? root.location_height + root.window_gap + root.counts_height : Math.max(root.location_height, root.counts_height)
    readonly property int window_gap: 6
    readonly property int pad: 8
    readonly property bool animating: root.visible && Popups.open_name === "keeptabs" && PowerSource.on_ac
    readonly property var current: root.sessions[root.selected] || null

    function ensure_visible(i) {
        party_list.positionViewAtIndex(i, ListView.Contain);
    }

    function state_label(state) {
        if (state === "done") return "LEVEL UP";
        return (state || "idle").toUpperCase();
    }

    FontMetrics {
        id: title_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-1)
    }

    FontMetrics {
        id: stat_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
    }

    // The widest values a row's second line holds, so the bars line up from row to row. Hours have no upper bound,
    // so LV also measures every age in the list.
    readonly property real lv_width: root.sessions.reduce((widest, s) => Math.max(widest, stat_metrics.font && stat_metrics.advanceWidth("LV " + Fmt.age(s.since))), lv_floor.advanceWidth)

    TextMetrics {
        id: lv_floor
        font: stat_metrics.font
        text: "LV 88m"
    }

    TextMetrics {
        id: tokens_widest
        font: stat_metrics.font
        text: "888k/888k"
    }

    TextMetrics {
        id: pct_widest
        font: stat_metrics.font
        text: "100%"
    }

    // 0..1 pulse for the waiting state word. The loader drops its loop when the popup or tab goes, on battery and when
    // nothing waits; the pulse then reads 0, the fully lit word.
    readonly property real pulse: pulser.item ? pulser.item.level : 0

    Loader {
        id: pulser
        active: root.animating && root.sessions.some(s => s.state === "waiting")

        sourceComponent: Item {
            property real level

            SequentialAnimation on level {
                loops: Animation.Infinite
                NumberAnimation { from: 0; to: 1; duration: 450; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1; to: 0; duration: 450; easing.type: Easing.InOutSine }
            }
        }
    }

    Ff7.Ff7Window {
        id: party_window
        visible: root.sessions.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: bottom_area.top
        anchors.bottomMargin: root.window_gap

        ListView {
            id: party_list
            anchors.fill: parent
            anchors.margins: root.pad
            clip: true
            model: root.sessions
            currentIndex: root.selected
            boundsBehavior: Flickable.StopAtBounds
            // Another tab shrinks this list, which would leave the selected row clipped on the way back.
            onHeightChanged: Qt.callLater(root.ensure_visible, root.selected)

            delegate: Item {
                id: member
                required property var modelData
                required property int index
                readonly property bool is_selected: member.index === root.selected
                readonly property bool ctx: Fmt.has_context(member.modelData)
                readonly property bool waiting: member.modelData.state === "waiting"
                readonly property bool asleep: Fmt.group_of(member.modelData.state) === "idle"
                readonly property real used_pct: Fmt.context_used_pct(member.modelData)
                readonly property color text_color: member.asleep ? root.st.text_dim : root.st.text_fg
                // The context figures and bar: the row's own color until the context runs high.
                readonly property color level_color: Fmt.context_bar_color(member.used_pct, Object.assign({}, root.colors, { text_primary: member.text_color }))

                width: party_list.width
                height: party_list.height / Math.max(1, Math.floor(party_list.height / root.min_row_height))
                // Large text has no room for the window size, so only the tokens used stay.
                readonly property bool compact: root.lv_width + tokens_widest.advanceWidth + pct_widest.advanceWidth > member.width * 0.5

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 1
                    anchors.bottomMargin: 1
                    radius: Style.radius(3)
                    color: Qt.alpha(Theme.fg_strong, 0.12)
                    visible: member.is_selected
                }

                HandCursor {
                    visible: member.is_selected
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 18
                }

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 22
                    anchors.rightMargin: 6
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: member.modelData.title || "Untitled"
                            color: member.text_color
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }

                        Text {
                            text: root.state_label(member.modelData.state)
                            color: Fmt.state_color(member.modelData.state, root.colors)
                            opacity: member.waiting ? 1 - 0.65 * root.pulse : 1
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                            font.bold: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.preferredWidth: root.lv_width
                            text: "LV " + Fmt.age(member.modelData.since)
                            color: member.text_color
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        Text {
                            Layout.preferredWidth: member.compact ? implicitWidth : tokens_widest.advanceWidth
                            text: member.compact ? Fmt.context_tokens(member.modelData).split("/")[0] : Fmt.context_tokens(member.modelData)
                            color: member.level_color
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        AtbBar {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            implicitHeight: 5
                            value: member.used_pct / 100
                            fill_color: Fmt.context_bar_color(member.used_pct, root.colors)
                            // A lit top would wash the red out to pink.
                            shade_color: Fmt.context_hot(member.used_pct) ? fill_color : Qt.lighter(fill_color, 1.4)
                            opacity: member.asleep ? 0.5 : 1
                        }

                        Text {
                            Layout.preferredWidth: pct_widest.advanceWidth
                            horizontalAlignment: Text.AlignRight
                            text: member.ctx ? member.modelData.context_pct + "%" : "--"
                            color: member.level_color
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.on_select(member.index);
                        root.on_activate(member.modelData.id);
                    }
                }
            }
        }
    }

    GridLayout {
        id: bottom_area
        visible: root.sessions.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.bottom_height
        columns: root.stacked ? 1 : 2
        columnSpacing: root.window_gap
        rowSpacing: root.window_gap

        Ff7.Ff7Window {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: root.location_height

            Column {
                id: location_column
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: root.pad
                spacing: 2

                RowLayout {
                    width: parent.width
                    spacing: 0

                    Text {
                        id: project_name
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: Math.ceil(implicitWidth)
                        elide: Text.ElideRight
                        text: root.current ? root.current.project || "" : ""
                        color: root.st.text_fg
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-2)
                    }

                    Text {
                        // A long place leaves the project name some room, and keeps its window number and command.
                        Layout.maximumWidth: location_column.width - Math.min(Math.ceil(project_name.implicitWidth), location_column.width * 0.3)
                        elide: Text.ElideMiddle
                        text: root.current ? " · " + (root.current.where || "") : ""
                        color: root.st.text_fg
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-2)
                    }

                    Item {
                        Layout.fillWidth: true
                    }
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current && Fmt.has_context(root.current) ? "Context " + Fmt.context_tokens(root.current) + " (" + root.current.context_pct + "%)" : "Context unknown"
                    color: root.st.text_dim
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current ? (root.current.agent || "claude") + " · " + Fmt.age(root.current.since) : ""
                    color: root.st.text_dim
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                }
            }
        }

        Ff7.Ff7Window {
            Layout.fillWidth: root.stacked
            Layout.fillHeight: true
            Layout.preferredWidth: count_grid.implicitWidth + 2 * root.pad
            Layout.preferredHeight: root.counts_height

            // Two states a line, each a label with its number at the right, as the game sets out Time and Gil.
            GridLayout {
                id: count_grid
                anchors.fill: parent
                anchors.margins: root.pad
                columns: 2
                columnSpacing: 14
                rowSpacing: 2

                Repeater {
                    model: Object.keys(root.counts)

                    RowLayout {
                        id: count_cell
                        required property string modelData
                        Layout.fillWidth: true
                        spacing: 8
                        opacity: root.counts[count_cell.modelData] > 0 ? 1 : 0.55

                        Text {
                            Layout.fillWidth: true
                            text: root.state_label(count_cell.modelData)
                            color: Fmt.state_color(count_cell.modelData, root.colors)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                            font.bold: true
                        }

                        Text {
                            // Room for two digits, so the window keeps its width as counts change.
                            Layout.preferredWidth: pct_widest.advanceWidth / 2
                            horizontalAlignment: Text.AlignRight
                            text: root.counts[count_cell.modelData]
                            color: root.st.text_fg
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }
                    }
                }
            }
        }
    }

    Ff7.Ff7Window {
        visible: root.sessions.length === 0
        anchors.fill: parent

        Text {
            anchors.centerIn: parent
            width: parent.width - 2 * root.pad
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed"
            color: root.st.text_dim
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-2)
        }
    }
}
