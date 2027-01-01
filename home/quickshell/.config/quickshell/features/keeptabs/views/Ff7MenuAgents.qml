import QtQuick
import QtQuick.Layouts
import qs.core
import qs.ui.menu
import qs.styles.ff7.widgets as Ff7
import qs.theme
import qs.ui.gauges
import qs.features.popups
import "KeeptabsFormat.js" as Fmt

// The Agents tab as the FF7 main menu: a party window of sessions (LV = time in state, HP = context left,
// Limit bar = context used). Below it, the Location window describes the selected one and the window where the game
// shows Time and Gil counts the sessions in each state.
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

    // 0..1 pulse for the waiting Limit bar; on battery the bar stays the plain warning color.
    property real flash: 0

    function ensure_visible(i) {
        party_list.positionViewAtIndex(i, ListView.Contain);
    }

    function has_context(s) {
        return s.context_pct !== null && s.context_pct !== undefined;
    }

    // HP is the context left, in thousands like FF7's four-digit HP.
    function hp_text(s) {
        if (!root.has_context(s)) return "--/--";
        return Fmt.fmt_tokens(Math.max(0, s.context_window - s.context_used)) + "/" + Fmt.fmt_tokens(s.context_window);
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
        id: hp_widest
        font: stat_metrics.font
        text: "888k/888k"
    }

    TextMetrics {
        id: pct_widest
        font: stat_metrics.font
        text: "100%"
    }

    SequentialAnimation on flash {
        running: root.animating && root.sessions.some(s => s.state === "waiting")
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 450; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: 450; easing.type: Easing.InOutSine }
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

            delegate: Item {
                id: member
                required property var modelData
                required property int index
                readonly property bool is_selected: member.index === root.selected
                readonly property bool ctx: root.has_context(member.modelData)
                readonly property bool waiting: member.modelData.state === "waiting"
                readonly property bool idle: member.modelData.state !== "waiting" && member.modelData.state !== "running" && member.modelData.state !== "done"
                readonly property real pct: member.ctx ? Math.max(0, Math.min(100, member.modelData.context_pct)) : 0
                readonly property color text_color: member.idle ? root.st.text_dim : root.st.text_fg

                width: party_list.width
                height: party_list.height / Math.max(1, Math.floor(party_list.height / root.min_row_height))
                // Large text has no room for both halves of HP, so only the HP left stays.
                readonly property bool compact: root.lv_width + hp_widest.advanceWidth + pct_widest.advanceWidth > member.width * 0.5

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
                            text: "HP"
                            color: root.st.text_dim
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                        }

                        Text {
                            Layout.preferredWidth: member.compact ? implicitWidth : hp_widest.advanceWidth
                            text: member.compact ? root.hp_text(member.modelData).split("/")[0] : root.hp_text(member.modelData)
                            color: member.pct >= 85 ? Style.pal.warning : member.text_color
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        AtbBar {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.alignment: Qt.AlignVCenter
                            implicitHeight: 5
                            value: member.ctx ? 1 - member.pct / 100 : 0
                            opacity: member.idle ? 0.5 : 1
                        }

                        Text {
                            text: "LIMIT"
                            color: root.st.text_dim
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                        }

                        AtbBar {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.alignment: Qt.AlignVCenter
                            implicitHeight: 5
                            ticks: true
                            value: member.waiting ? 1 : member.pct / 100
                            fill_color: member.waiting ? Qt.tint(Style.pal.warning, Qt.alpha(Theme.fg_strong, PowerSource.on_ac ? 0.6 * root.flash : 0)) : Fmt.context_bar_color(member.pct, root.colors)
                            shade_color: member.waiting ? fill_color : Qt.lighter(fill_color, 1.4)
                            opacity: member.idle ? 0.5 : 1
                        }

                        Text {
                            Layout.preferredWidth: pct_widest.advanceWidth
                            horizontalAlignment: Text.AlignRight
                            text: member.ctx ? member.modelData.context_pct + "%" : "--"
                            color: member.text_color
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

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current ? (root.current.project || "") + " · " + (root.current.where || "") : ""
                    color: root.st.text_fg
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-2)
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current && root.has_context(root.current) ? "Context " + Fmt.fmt_tokens(root.current.context_used) + "/" + Fmt.fmt_tokens(root.current.context_window) + " (" + root.current.context_pct + "%)" : "Context unknown"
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
