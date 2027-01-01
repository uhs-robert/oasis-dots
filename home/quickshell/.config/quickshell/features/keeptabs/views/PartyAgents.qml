pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.core
import qs.ui
import qs.ui.effects
import qs.styles.nes.widgets
import qs.theme
import qs.features.popups
import "../../../styles/nes/widgets/Slimes.js" as Slimes
import "KeeptabsFormat.js" as Fmt

// The Agents tab as a Dragon Quest party roster: the count of each state across the top as the party's status, then one
// window listing every session with its slime under state headings. The row under the cursor unfolds to its full title,
// place and state. Contract as AgentsView.
Item {
    id: root

    readonly property int wanted_width: 440
    readonly property int wanted_height: Style.px(404)
    readonly property int row_h: Style.px(18)
    readonly property int heading_h: Style.px(18)
    // The age column's width in characters, shared by the rows so the percentages stay in line.
    readonly property int age_chars: root.sessions.reduce((widest, x) => Math.max(widest, Fmt.age(x.since).length), 3)

    property var sessions: []
    property int selected: 0
    property int pick_exit: 0
    property var st: Style
    property var on_select: function (i) {}
    property var on_activate: function (id) {}
    property bool draws_footer: false

    readonly property var counts: Fmt.state_counts(root.sessions)
    readonly property bool animating: PowerSource.on_ac && Popups.open_name === "keeptabs" && root.visible
    property bool beat: false
    readonly property color low_color: Style.pal.warning

    // RUNNING takes the accent, except where that is a red or salmon that reads as NEEDS YOU. Hue, not RGB distance:
    // a salmon accent sits nearer the error color in RGB than a pure red one does.
    readonly property color running_color: root.same_hue(root.st.text_primary, Style.pal.error) ? Style.pal.info : root.st.text_primary
    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.running_color, text_dim: root.st.text_dim })

    // Within 20 degrees on the color wheel; a grey has no hue (-1) and matches nothing.
    function same_hue(a: color, b: color): bool {
        if (a.hslHue < 0 || b.hslHue < 0) return false;
        const turn = Math.abs(a.hslHue - b.hslHue);
        return Math.min(turn, 1 - turn) * 360 < 20;
    }

    readonly property var verbs: ({
        waiting: "awaits orders.",
        done: "defeated the task! Gained EXP.",
        running: "is fighting.",
        idle: "is asleep. ZZZ"
    })

    function slime_colors(session): var {
        const idle = Fmt.group_of(session.state) === "idle";
        const codex = session.agent === "codex";
        const body = idle ? Style.pal.fg_muted : codex ? Style.pal.red : Style.pal.blue;
        const shine = idle ? Style.pal.fg_dim : codex ? Style.pal.bright_red : Style.pal.bright_blue;
        return [Style.pal.bg_crust, Style.pal.fg_strong, Style.pal.yellow, Style.pal.bright_yellow, body, shine, Style.pal.fg_dim, Style.pal.red];
    }

    Timer {
        running: root.animating
        interval: 500
        repeat: true
        onTriggered: root.beat = !root.beat
        onRunningChanged: if (!running) root.beat = false
    }

    Text {
        anchors.centerIn: parent
        visible: root.sessions.length === 0
        text: root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed"
        color: root.st.text_dim
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
    }

    // The list scrolls by whole rows, so no row is ever cut at an edge. `anchor_row` is the top row before the latest
    // move: every layout pass places the list from it, so a pass that ran on half-updated row heights leaves no trace.
    property int top_row: 0
    property int anchor_row: 0
    // False after a wheel scroll, which may leave the selected row out of view until the cursor next moves or a refresh
    // brings the list back to it.
    property bool following: true
    property real scroll_offset: 0
    property bool more_below: false

    function ensure_visible(i) {
        root.anchor_row = root.top_row;
        root.following = true;
        Qt.callLater(root.place_rows);
    }

    // The popup calls ensure_visible after its own moves only, and anything may set `selected`.
    onSelectedChanged: root.ensure_visible(root.selected)

    function place_rows() {
        const n = entries.count;
        const last = n > 0 ? entries.itemAt(n - 1) : null;
        // After a refresh every new row sits at y 0 until the column places it, which would reset the top row.
        if (!last || viewport.height <= 0 || (n > 1 && last.y === 0)) return;
        const end = last.y + last.height;
        let max_top = 0;
        while (max_top < n - 1 && end - entries.itemAt(max_top).y > viewport.height) max_top++;

        let top = root.anchor_row;
        if (root.following) {
            const index = Math.max(0, Math.min(root.selected, n - 1));
            const row = entries.itemAt(index);
            top = Math.min(top, index);
            while (top < index && row.y + row.height - entries.itemAt(top).y > viewport.height) top++;
        }
        root.top_row = Math.max(0, Math.min(top, max_top));
        root.scroll_offset = entries.itemAt(root.top_row).y;
        root.more_below = end - root.scroll_offset > viewport.height;
    }

    function scroll_rows(step) {
        root.anchor_row = Math.max(0, root.top_row + step);
        root.following = false;
        root.place_rows();
    }

    WheelStepper {
        id: wheel_stepper
    }

    // One of Dragon Quest's "more" arrows, set into the window's border so it never covers a row.
    component MoreArrow: Rectangle {
        property alias glyph: arrow_text.text

        anchors.right: parent.right
        anchors.rightMargin: 18
        width: arrow_text.implicitWidth + 8
        height: arrow_text.implicitHeight + 2
        color: Theme.bg_crust

        Text {
            id: arrow_text
            anchors.centerIn: parent
            color: Theme.fg_strong
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-3)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        visible: root.sessions.length > 0
        spacing: 8

        DqWindow {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Layout.preferredHeight: Math.max(Style.px(58), tallies.implicitHeight + 20)

            RowLayout {
                id: tallies
                anchors.fill: parent
                anchors.margins: 10
                spacing: 0

                Repeater {
                    // The states rather than `counts`, so a refresh keeps the cells.
                    model: Object.keys(Fmt.state_counts([]))

                    delegate: Item {
                        id: stat
                        required property string modelData
                        readonly property int count: root.counts[stat.modelData]
                        readonly property color tone: stat.count > 0 ? Fmt.state_color(stat.modelData, root.colors) : root.st.text_muted

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        implicitHeight: tally.implicitHeight

                        Column {
                            id: tally
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(implicitWidth, stat.width - 4)
                                fontSizeMode: Text.HorizontalFit
                                text: Fmt.group_label(stat.modelData)
                                color: stat.tone
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-3)
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: stat.count
                                color: stat.tone
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(10)
                            }
                        }
                    }
                }
            }
        }

        DqWindow {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Item {
                id: viewport
                anchors.fill: parent
                anchors.margins: 10
                // Large text makes the arrows on the border taller than the margin.
                anchors.topMargin: Math.max(10, up_arrow.height - 1)
                anchors.bottomMargin: Math.max(10, down_arrow.height - 1)
                clip: true
                onHeightChanged: Qt.callLater(root.place_rows)

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const notches = wheel_stepper.consume_event(event);
                        if (notches !== 0) root.scroll_rows(-notches);
                    }
                }

                Column {
                    width: parent.width
                    y: -root.scroll_offset
                    onPositioningComplete: root.place_rows()

                    Repeater {
                        id: entries
                        model: root.sessions

                        // The heading is part of its group's first row, so scrolling to that row shows it too.
                        delegate: Column {
                            id: entry
                            required property var modelData
                            required property int index
                            readonly property var rule: Fmt.rule_for(root.sessions, entry.index)
                            readonly property bool is_selected: entry.index === root.selected
                            readonly property string group: Fmt.group_of(entry.modelData.state)
                            readonly property bool has_context: entry.modelData.context_pct !== null && entry.modelData.context_pct !== undefined
                            readonly property bool hot: entry.has_context && Fmt.context_hot(entry.modelData.context_pct)
                            // Opacity, not `visible`, which would take the row out of the column. The top row counts as whole even when
                            // large text makes it taller than the window: it is clipped rather than hidden.
                            readonly property bool whole: entry.y === root.scroll_offset || (entry.y > root.scroll_offset && entry.y + entry.height <= root.scroll_offset + viewport.height)

                            width: viewport.width
                            opacity: entry.whole ? 1 : 0

                            Item {
                                visible: entry.rule !== null
                                width: parent.width
                                height: Math.max(root.heading_h, heading.implicitHeight + 4)

                                Text {
                                    id: heading
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 4
                                    text: entry.rule ? entry.rule.label : ""
                                    color: Fmt.state_color(entry.group, root.colors)
                                    font.family: root.st.font_family
                                    font.pixelSize: root.st.fs(-3)
                                }
                            }

                            Item {
                                width: parent.width
                                height: Math.max(root.row_h, row.implicitHeight + (entry.is_selected ? 8 : 0))

                                RowLayout {
                                    id: row
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 2
                                    y: entry.is_selected ? 3 : Math.round((parent.height - row.implicitHeight) / 2)
                                    spacing: 6

                                    Text {
                                        Layout.alignment: Qt.AlignTop
                                        Layout.topMargin: 3
                                        text: Style.row_cursor
                                        opacity: !entry.is_selected ? 0 : root.beat || !root.animating ? 1 : 0.4
                                        color: Theme.fg_strong
                                        font.family: root.st.font_family
                                        font.pixelSize: root.st.fs(-3)
                                    }

                                    Item {
                                        Layout.alignment: Qt.AlignTop
                                        Layout.preferredWidth: Slimes.SIZE
                                        Layout.preferredHeight: Slimes.SIZE + 1

                                        PixelSprite {
                                            y: entry.group === "waiting" && root.beat ? 0 : 1
                                            pixel: 1
                                            colors: root.slime_colors(entry.modelData)
                                            rows: entry.group === "done" ? Slimes.KING_SLIME : Slimes.SLIME
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            elide: Text.ElideRight
                                            wrapMode: entry.is_selected ? Text.Wrap : Text.NoWrap
                                            lineHeight: 1.25
                                            maximumLineCount: entry.is_selected ? 3 : 1
                                            textFormat: Text.PlainText
                                            text: entry.modelData.title || "Untitled"
                                            color: entry.is_selected ? Theme.fg_strong : entry.group === "idle" ? root.st.text_dim : root.st.text_fg
                                            font.family: root.st.font_family
                                            font.pixelSize: root.st.fs(-2)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            visible: entry.is_selected
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: (entry.modelData.project || "") + " · " + (entry.modelData.where || "") + " · " + (entry.modelData.agent || "claude")
                                            color: root.st.text_muted
                                            font.family: root.st.font_family
                                            font.pixelSize: root.st.fs(-3)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            visible: entry.is_selected
                                            elide: Text.ElideRight
                                            text: entry.group.toUpperCase() + " " + root.verbs[entry.group] + (entry.has_context ? "  " + Fmt.fmt_tokens(entry.modelData.context_used) + "/" + Fmt.fmt_tokens(entry.modelData.context_window) : "")
                                            color: Fmt.state_color(entry.group, root.colors)
                                            font.family: root.st.font_family
                                            font.pixelSize: root.st.fs(-3)
                                        }
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignTop
                                        Layout.topMargin: 3
                                        Layout.preferredWidth: root.st.fs(-3) * 4
                                        horizontalAlignment: Text.AlignRight
                                        text: entry.has_context ? entry.modelData.context_pct + "%" : "--"
                                        color: entry.hot ? root.low_color : root.st.text_muted
                                        font.family: root.st.font_family
                                        font.pixelSize: root.st.fs(-3)
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignTop
                                        Layout.topMargin: 3
                                        Layout.preferredWidth: root.st.fs(-3) * root.age_chars
                                        horizontalAlignment: Text.AlignRight
                                        text: Fmt.age(entry.modelData.since)
                                        color: root.st.text_muted
                                        font.family: root.st.font_family
                                        font.pixelSize: root.st.fs(-3)
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: entry.whole
                                    onClicked: {
                                        root.on_select(entry.index);
                                        root.on_activate(entry.modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            MoreArrow {
                id: up_arrow
                visible: root.top_row > 0
                y: -1
                glyph: "▲"
            }

            MoreArrow {
                id: down_arrow
                visible: root.more_below
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -1
                opacity: root.beat || !root.animating ? 1 : 0.3
                glyph: "▼"
            }
        }
    }
}
