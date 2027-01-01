import QtQuick
import QtQuick.Layouts
import qs.core
import qs.ui.menu
import qs.styles.snes.widgets as Snes
import qs.theme
import qs.features.popups
import "KeeptabsFormat.js" as Fmt

// The Agents tab as the FF6 battle screen, in the layout of the FF7 view: a party window of sessions (LV = time in
// state, HP = context left, with its gauge and percentage), and below it a window that describes the selected one
// beside a count per state.
// Inputs and callbacks are the contract in AgentsView.qml.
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
    // Six rows at the default text size; larger text fits fewer rather than growing the popup further.
    readonly property int visible_rows: 6
    readonly property real min_row_height: Math.max(Style.px(46), Math.ceil(title_metrics.height + stat_metrics.height) + 2)
    readonly property real wanted_height: Math.min(Style.px(440), root.visible_rows * root.min_row_height + 2 * root.arrow_room + root.drop + root.window_gap + root.bottom_height)
    readonly property var counts: Fmt.state_counts(root.sessions)
    // Large text leaves the Location window too narrow beside the counts, so the counts go under it.
    readonly property bool stacked: count_grid.implicitWidth + 2 * root.pad + root.drop > root.width * 0.55
    readonly property real location_height: Math.max(Style.px(56), location_column.implicitHeight + 2 * root.pad) + root.drop
    readonly property real counts_height: count_grid.implicitHeight + 2 * root.pad + root.drop
    readonly property real bottom_height: root.stacked ? root.location_height + root.window_gap + root.counts_height : Math.max(root.location_height, root.counts_height)
    // A SnesWindow draws its shadow inside its own box, so with the shadow the windows stand as far apart as FF7's.
    readonly property int drop: 3
    readonly property int window_gap: 3
    readonly property int pad: 8
    // Above and below the rows, so a scroll arrow never covers one; the arrows grow with the text.
    readonly property int arrow_room: Math.max(root.pad, Math.ceil(arrow_metrics.tightBoundingRect.height) + 4)
    readonly property bool open: root.visible && Popups.open_name === "keeptabs"
    readonly property var current: root.sessions[root.selected] || null

    function ensure_visible(i) {
        party_list.positionViewAtIndex(i, ListView.Contain);
    }

    function has_context(s) {
        return s.context_pct !== null && s.context_pct !== undefined;
    }

    // HP is the context left.
    function hp_text(s) {
        if (!root.has_context(s)) return "--/--";
        return Fmt.fmt_tokens(Math.max(0, s.context_window - s.context_used)) + "/" + Fmt.fmt_tokens(s.context_window);
    }

    // The battle word for a state, as the rows and the counts spell it.
    function battle_word(state) {
        return state === "waiting" ? "Ready" : state === "done" ? "Victory" : state === "running" ? "Fight" : "Sleep";
    }

    function state_ink(state) {
        return state === "waiting" ? Theme.theme_label : state === "done" ? Theme.fg_strong : state === "running" ? Theme.theme_secondary : root.st.text_muted;
    }

    FontMetrics {
        id: title_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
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

    // The ink of a scroll arrow, which is much shorter than its line.
    TextMetrics {
        id: arrow_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-5)
        text: "▲"
    }

    TextMetrics {
        id: pct_widest
        font: stat_metrics.font
        text: "100%"
    }

    // Looping 0..1 clock for the blink of a waiting agent; stopped while the popup is closed and on battery, where
    // the blink holds its lit frame.
    property real phase: 0
    readonly property bool flash_on: !PowerSource.on_ac || Math.floor(root.phase * 4) % 2 === 0
    NumberAnimation on phase {
        running: root.open && PowerSource.on_ac && root.sessions.some(s => s.state === "waiting")
        from: 0
        to: 1
        duration: 2400
        loops: Animation.Infinite
    }

    Snes.SnesWindow {
        id: party_window
        visible: root.sessions.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: bottom_area.top
        anchors.bottomMargin: root.window_gap
        drop: root.drop
        lit: true

        ListView {
            id: party_list
            anchors.fill: party_window.panel
            anchors.leftMargin: root.pad
            anchors.rightMargin: root.pad
            anchors.topMargin: root.arrow_room
            anchors.bottomMargin: root.arrow_room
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
                readonly property bool asleep: member.modelData.state !== "waiting" && member.modelData.state !== "running" && member.modelData.state !== "done"
                readonly property real used_pct: member.ctx ? Math.max(0, Math.min(100, member.modelData.context_pct)) : 0
                readonly property real left_pct: member.ctx ? 100 - member.used_pct : 0
                readonly property color text_color: member.asleep ? Theme.fg_dim : Theme.fg_strong

                width: party_list.width
                height: party_list.height / Math.max(1, Math.floor(party_list.height / root.min_row_height))
                // Large text has no room for both halves of HP, so only the HP left stays.
                readonly property bool compact: root.lv_width + hp_widest.advanceWidth + pct_widest.advanceWidth > member.width * 0.55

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
                    x: member.waiting && root.flash_on ? 2 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 17
                    height: 11
                }

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 22
                    anchors.rightMargin: 6
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        RowLabel {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            label: member.modelData.title || "Untitled"
                            color: member.text_color
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-2)
                        }

                        Text {
                            text: root.battle_word(member.modelData.state)
                            color: root.state_ink(member.modelData.state)
                            opacity: member.waiting && !root.flash_on ? 0.35 : 1
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.preferredWidth: root.lv_width
                            text: "LV " + Fmt.age(member.modelData.since)
                            color: member.text_color
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        Text {
                            text: "HP"
                            color: Theme.theme_primary_light
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-5)
                        }

                        Text {
                            Layout.preferredWidth: member.compact ? implicitWidth : hp_widest.advanceWidth
                            text: member.compact ? root.hp_text(member.modelData).split("/")[0] : root.hp_text(member.modelData)
                            color: Fmt.context_hot(member.used_pct) ? Style.pal.warning : member.text_color
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: Style.number_font
                            font.pixelSize: root.st.fs(-3)
                        }

                        Snes.SnesGauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            implicitHeight: 6
                            dim: member.asleep
                            // A sliver stays when nothing is left, so run out does not look like unknown.
                            value: member.ctx ? Math.max(0.02, member.left_pct / 100) : 0
                            // Nearly out, the whole fill turns to the hot color.
                            hot_from: Fmt.context_hot(member.used_pct) ? 0 : 1
                        }

                        Text {
                            Layout.preferredWidth: pct_widest.advanceWidth
                            horizontalAlignment: Text.AlignRight
                            text: member.ctx ? Math.round(member.left_pct) + "%" : "--"
                            color: member.text_color
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: Style.number_font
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

        Text {
            visible: !party_list.atYBeginning
            y: 3 - baselineOffset - arrow_metrics.tightBoundingRect.y
            anchors.right: party_window.panel.right
            anchors.rightMargin: 10
            text: "▲"
            color: Theme.fg_strong
            font: arrow_metrics.font
        }

        Text {
            visible: !party_list.atYEnd
            y: party_window.panel.height - 3 - baselineOffset - arrow_metrics.tightBoundingRect.y - arrow_metrics.tightBoundingRect.height
            anchors.right: party_window.panel.right
            anchors.rightMargin: 10
            text: "▼"
            color: Theme.fg_strong
            font: arrow_metrics.font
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

        Snes.SnesWindow {
            id: location_window
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: root.location_height
            drop: root.drop

            Column {
                id: location_column
                anchors.left: location_window.panel.left
                anchors.right: location_window.panel.right
                anchors.verticalCenter: location_window.panel.verticalCenter
                anchors.margins: root.pad
                spacing: 4

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current ? (root.current.project || "") + " · " + (root.current.where || "") : ""
                    color: Theme.fg_strong
                    style: Text.Raised
                    styleColor: Style.text_shadow
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current && root.has_context(root.current) ? "Context used " + Fmt.fmt_tokens(root.current.context_used) + " (" + root.current.context_pct + "%)" : "Context unknown"
                    color: Theme.theme_primary_light
                    style: Text.Raised
                    styleColor: Style.text_shadow
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current ? (root.current.agent || "claude") + " · " + Fmt.age(root.current.since) : ""
                    color: Theme.theme_primary_light
                    style: Text.Raised
                    styleColor: Style.text_shadow
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                }
            }
        }

        Snes.SnesWindow {
            id: counts_window
            Layout.fillWidth: root.stacked
            Layout.fillHeight: true
            Layout.preferredWidth: count_grid.implicitWidth + 2 * root.pad + root.drop
            Layout.preferredHeight: root.counts_height
            drop: root.drop

            // Two states a line, each a word with its number at the right, as the FF7 view sets them out.
            GridLayout {
                id: count_grid
                anchors.fill: counts_window.panel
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
                            text: root.battle_word(count_cell.modelData)
                            color: root.state_ink(count_cell.modelData)
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        Text {
                            // Room for two digits, so the window keeps its width as counts change.
                            Layout.preferredWidth: pct_widest.advanceWidth / 2
                            horizontalAlignment: Text.AlignRight
                            text: root.counts[count_cell.modelData]
                            color: Theme.fg_strong
                            style: Text.Raised
                            styleColor: Style.text_shadow
                            font.family: Style.number_font
                            font.pixelSize: root.st.fs(-3)
                        }
                    }
                }
            }
        }
    }

    Snes.SnesWindow {
        visible: root.sessions.length === 0
        anchors.fill: parent
        drop: root.drop

        Text {
            anchors.centerIn: parent.panel
            width: parent.panel.width - 2 * root.pad
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed"
            color: Theme.fg_strong
            style: Text.Raised
            styleColor: Style.text_shadow
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-2)
        }
    }
}
