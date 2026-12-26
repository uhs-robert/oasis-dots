pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.ui.frames
import qs.ui.gauges
import qs.ui.scroll
import qs.styles.metroid.widgets
import qs.theme
import qs.features.popups
import "KeeptabsFormat.js" as Fmt
import "../../../ui/scroll/ScrollCue.js" as Cue

// The Agents tab as a Scan Visor logbook: sessions are entries in a list with a scan marker each, under a count per
// state, and the selected one opens in the entry panel beside it as a scan result. Waiting entries are critical (red,
// pulsing), running ones scan (orange), done ones are scanned (blue) and idle ones stay dim. The contract is
// AgentsView's.
Item {
    id: root

    property var sessions: []
    property int selected: 0
    property int pick_exit: 0
    property var st: Style
    property var on_select: function (i) {}
    property var on_activate: function (id) {}
    property bool draws_footer: false
    // Full names need the room; without this the popup is only as wide as the bar island it hangs from.
    readonly property real wanted_width: 500

    // --- What the entries say, apart from how they are laid out ---

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property color visor: Style.pal.primary
    readonly property color visor_light: Style.pal.primary_light
    readonly property bool animating: Popups.open_name === "keeptabs" && root.visible
    readonly property var entry: root.sessions.length > 0 ? root.sessions[Math.max(0, Math.min(root.selected, root.sessions.length - 1))] : null
    readonly property bool entry_has_context: !!root.entry && root.has_context(root.entry)
    readonly property string entry_state: root.entry ? root.state_of(root.entry) : "idle"

    readonly property var state_notes: ({ waiting: "Awaiting operator input.", running: "Unit active. Scan in progress.", done: "Task complete. Awaiting review.", idle: "Unit dormant." })

    // The states that have entries, most urgent first.
    readonly property var tallies: Object.keys(root.state_notes).map(kind => ({ kind: kind, count: root.sessions.filter(s => root.state_of(s) === kind).length })).filter(t => t.count > 0)

    readonly property var entry_fields: root.entry ? [
        { label: "UNIT", value: root.capitalized(root.entry.agent || "claude") },
        { label: "PROJECT", value: root.entry.project || "--" },
        { label: "PLACE", value: root.entry.where || "--" },
        { label: "STATE", value: root.capitalized(root.entry_state), tone: root.marker_color(root.entry_state), detail: Fmt.age(root.entry.since) }
    ] : []

    function state_of(s) {
        return s.state in root.state_notes ? s.state : "idle";
    }

    function has_context(s) {
        return s.context_pct !== null && s.context_pct !== undefined;
    }

    function capitalized(word) {
        return word.charAt(0).toUpperCase() + word.slice(1);
    }

    function two_digits(n) {
        return String(n).padStart(2, "0");
    }

    function marker_color(state) {
        if (state === "waiting") return Style.pal.red;
        if (state === "running") return Style.pal.bright_yellow;
        if (state === "done") return root.visor_light;
        return root.st.text_dim;
    }

    // --- Layout ---

    function ensure_visible(i) {
        entry_column.forceLayout();
        const row = entries.itemAt(i);
        if (row) entry_list.contentY = Cue.reveal_target(row.y, row.height, entry_list.contentY, entry_list.height, entry_column.height, 0, entry_cue.fade_height);
    }

    FontMetrics {
        id: pct_metrics
        font.family: Style.number_font
        font.pixelSize: root.st.fs(-7)
    }

    FontMetrics {
        id: label_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
        font.letterSpacing: 2
    }

    component Caps: Text {
        color: root.visor
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
        font.letterSpacing: 2
    }

    component Marker: Item {
        id: marker
        property string kind: "idle"
        property bool live: false
        readonly property color tone: root.marker_color(marker.kind)

        width: 9
        height: 9
        clip: true

        Rectangle {
            anchors.fill: parent
            color: marker.kind === "idle" ? "transparent" : Qt.alpha(marker.tone, marker.kind === "done" ? 0.55 : 0.85)
            border.width: 1
            border.color: marker.tone
        }

        // The scan line crossing a running entry's marker.
        Rectangle {
            visible: marker.kind === "running"
            y: 3
            width: parent.width
            height: 2
            color: Style.pal.fg_strong

            NumberAnimation on y {
                running: marker.live && marker.kind === "running"
                loops: Animation.Infinite
                from: -2
                to: marker.height
                duration: 900
            }
        }

        SequentialAnimation on opacity {
            running: marker.live && marker.kind === "waiting"
            loops: Animation.Infinite
            onRunningChanged: if (!running) marker.opacity = 1

            NumberAnimation { to: 0.25; duration: 420 }
            NumberAnimation { to: 1; duration: 420 }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.sessions.length === 0
        text: root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed"
        color: root.st.text_dim
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
    }

    RowLayout {
        anchors.fill: parent
        visible: root.sessions.length > 0
        spacing: 8

        Item {
            id: log
            Layout.preferredWidth: Math.round(root.width * 0.49)
            Layout.fillHeight: true

            Row {
                id: count_line
                x: 8
                height: Style.px(18)
                spacing: 12

                Caps {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "LOG " + root.two_digits(root.sessions.length)
                    rightPadding: 6
                }

                Repeater {
                    model: root.tallies

                    Row {
                        id: tally
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Marker {
                            anchors.verticalCenter: parent.verticalCenter
                            kind: tally.modelData.kind
                        }

                        Text {
                            text: root.two_digits(tally.modelData.count)
                            color: root.marker_color(tally.modelData.kind)
                            font.family: Style.number_font
                            font.pixelSize: root.st.fs(-7)
                        }
                    }
                }
            }

            // A Flickable over a Column, not a ListView: rows are one or two lines, and a ListView only estimates the
            // content height and origin of uneven rows, which leaves the cursor's row cut off at an end.
            Flickable {
                id: entry_list
                y: count_line.height + 4
                width: parent.width
                height: parent.height - y
                clip: true
                contentHeight: entry_column.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: entry_column
                    width: parent.width
                    spacing: 2

                    Repeater {
                        id: entries
                        model: root.sessions

                        Item {
                            id: entry_row
                            required property var modelData
                            required property int index
                            readonly property bool is_selected: entry_row.index === root.selected

                            width: entry_list.width
                            height: name.height + Style.px(10)

                            Rectangle {
                                anchors.fill: parent
                                color: Qt.alpha(root.visor, entry_row.is_selected ? 0.1 : 0.03)
                            }

                            ScanLock {
                                shown: entry_row.is_selected && root.animating
                                visible: entry_row.is_selected
                            }

                            Marker {
                                x: 8
                                y: name.y + Math.round((name.height / name.lineCount - height) / 2)
                                kind: root.state_of(entry_row.modelData)
                                live: root.animating
                            }

                            Text {
                                id: name
                                x: 25
                                anchors.verticalCenter: parent.verticalCenter
                                width: pct.x - x - 6
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: entry_row.modelData.title || "Untitled"
                                color: entry_row.is_selected ? Style.pal.fg_strong : root.st.text_muted
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-2)
                            }

                            // Level with the name's first line.
                            Text {
                                id: pct
                                x: parent.width - width - 8
                                y: name.y
                                width: Math.ceil(pct_metrics.advanceWidth("100%"))
                                height: name.height / name.lineCount
                                horizontalAlignment: Text.AlignRight
                                verticalAlignment: Text.AlignVCenter
                                text: root.has_context(entry_row.modelData) ? entry_row.modelData.context_pct + "%" : "--"
                                color: root.has_context(entry_row.modelData) ? Fmt.context_bar_color(entry_row.modelData.context_pct, root.colors) : root.st.text_dim
                                opacity: entry_row.is_selected ? 1 : 0.8
                                font: pct_metrics.font
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    root.on_select(entry_row.index);
                                    root.on_activate(entry_row.modelData.id);
                                }
                            }
                        }
                    }
                }
            }

            ScrollCue {
                id: entry_cue
                target: entry_list
                st: root.st
                gutter: 8
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0

            VisorGlass {
                anchors.fill: parent
                visible: true
                top_cut: 4
                border_color: Qt.alpha(root.visor, 0.4)
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                anchors.bottomMargin: 14
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Caps {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        text: "ENTRY " + root.two_digits(root.selected + 1) + "/" + root.two_digits(root.sessions.length)
                        color: root.marker_color(root.entry_state)
                    }

                    // Never elided: the state word keeps its full width and the index gives way.
                    Caps {
                        text: root.entry_state.toUpperCase()
                        color: root.marker_color(root.entry_state)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: root.entry ? (root.entry.title || "Untitled") : ""
                    color: Style.pal.fg_strong
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-1)
                    font.bold: true
                }

                CompassRule {
                    Layout.fillWidth: true
                    color: Qt.alpha(root.visor, 0.6)
                }

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    wrapMode: Text.Wrap
                    text: root.state_notes[root.entry_state]
                    color: root.st.text_fg
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                }

                Column {
                    Layout.fillWidth: true

                    Repeater {
                        model: root.entry_fields

                        Item {
                            id: field
                            required property var modelData
                            required property int index

                            width: parent.width
                            height: Style.px(20)

                            Caps {
                                id: field_label
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.ceil(label_metrics.advanceWidth("PROJECT")) + 10
                                text: field.modelData.label
                            }

                            Text {
                                id: field_value
                                x: field_label.width
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, parent.width - x)
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: field.modelData.value
                                color: field.modelData.tone || root.st.text_fg
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-3)
                            }

                            Text {
                                visible: !!field.modelData.detail
                                x: field_value.x + field_value.width
                                anchors.verticalCenter: parent.verticalCenter
                                text: " · " + field.modelData.detail
                                color: root.st.text_fg
                                font: field_value.font
                            }

                            Rectangle {
                                visible: field.index < root.entry_fields.length - 1
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: Qt.alpha(root.visor, 0.12)
                            }
                        }
                    }
                }

                Item {
                    Layout.fillHeight: true
                }

                // The context window as an energy count: the number, a tank per tenth, then a finer bar.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Caps {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignBottom
                        text: "CONTEXT"
                    }

                    Text {
                        id: energy
                        Layout.alignment: Qt.AlignBaseline
                        text: root.entry_has_context ? root.entry.context_pct : "--"
                        color: root.entry_has_context ? Fmt.context_bar_color(root.entry.context_pct, root.colors) : root.st.text_dim
                        font.family: Style.number_font
                        font.pixelSize: root.st.fs(-2) + 10
                    }

                    Text {
                        visible: root.entry_has_context
                        Layout.alignment: Qt.AlignBaseline
                        text: "%"
                        color: energy.color
                        font.family: Style.number_font
                        font.pixelSize: root.st.fs(-3)
                    }
                }

                Row {
                    id: tanks
                    Layout.fillWidth: true
                    Layout.preferredHeight: Style.px(10)
                    spacing: 3
                    readonly property int lit: root.entry_has_context ? Math.round(root.entry.context_pct / 10) : 0

                    Repeater {
                        model: 10

                        Rectangle {
                            required property int index
                            readonly property bool full: index < tanks.lit

                            width: (tanks.width - 9 * tanks.spacing) / 10
                            height: tanks.height
                            radius: 2
                            color: full ? energy.color : Qt.alpha(root.visor, 0.06)
                            border.width: 1
                            border.color: full ? energy.color : Qt.alpha(root.visor, 0.55)
                        }
                    }
                }

                SegBar {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    count: 30
                    gap: 1
                    last_lit: root.entry_has_context ? Math.round(root.entry.context_pct * 0.3) - 1 : -1
                    on_color: energy.color
                    off_color: Qt.alpha(root.visor, 0.14)
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        text: root.entry_has_context ? Fmt.fmt_tokens(root.entry.context_used) + " / " + Fmt.fmt_tokens(root.entry.context_window) + " tokens" : "No context reading"
                        color: root.st.text_dim
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-3)
                    }

                    Text {
                        visible: root.entry_has_context
                        text: root.entry_has_context ? Fmt.fmt_tokens(Math.max(0, root.entry.context_window - root.entry.context_used)) + " left" : ""
                        color: root.st.text_dim
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-3)
                    }
                }
            }
        }
    }
}
