import QtQuick
import QtQuick.Layouts
import qs.core
import qs.styles.ps2.widgets
import qs.theme
import qs.features.popups
import "BrowserShelves.js" as Shelves
import "KeeptabsFormat.js" as Fmt

// The Agents tab as the PS2 Browser's memory card screen: the selected session's save-info block and a tally of the
// states over shelves of save cubes, one per state, beside a pulsing rail. Same contract as AgentsView.qml.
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
    readonly property int wanted_height: Style.px(400)
    // The sizes are the design's until a larger Text size outgrows them, and then a line holds fewer cubes.
    readonly property int cube_top: Style.px(8)
    readonly property int cube_size: Style.px(28)
    readonly property int age_gap: Style.px(5)
    readonly property int label_x: 6
    readonly property var state_words: Object.keys(root.counts).map(x => x.toUpperCase())
    readonly property int label_width: Math.max(Style.px(72), root.label_x * 2 + Math.max(...root.state_words.map(x => root.text_width(small_metrics, x))))
    readonly property int cell_min: Math.max(Style.px(40), root.text_width(age_metrics, "00m") + Style.px(8))
    // Six until the view has a width.
    readonly property int columns: root.width > 0 ? Math.max(1, Math.min(6, Math.floor((root.width - rail.width - root.label_width) / root.cell_min))) : 6
    readonly property int line_height: Math.max(Style.px(58),
        root.cube_top + root.cube_size + root.age_gap + Math.ceil(age_metrics.height) + Style.px(3),
        root.cube_top + Math.ceil(small_metrics.height) + Math.ceil(count_metrics.height) + Style.px(3))
    readonly property int shelf_gap: Style.px(4)
    readonly property var counts: Fmt.state_counts(root.sessions)
    readonly property var shelving: Shelves.layout(root.sessions.map(x => Fmt.group_of(x.state)), Object.keys(root.counts), root.columns)
    readonly property bool moves_across: true
    readonly property bool is_open: Popups.open_name === "keeptabs" && root.visible
    readonly property var current: root.sessions[root.selected] ?? null
    readonly property bool has_context: root.current !== null && root.current.context_pct !== null && root.current.context_pct !== undefined
    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })

    // Calling advanceWidth alone binds to nothing; reading height first re-measures when the font changes.
    function text_width(metrics, text) {
        return metrics.height > 0 ? Math.ceil(metrics.advanceWidth(text)) : 0;
    }

    function nav_target(i, dx, dy) {
        return Shelves.nav_target(root.shelving, i, dx, dy);
    }

    // Session id to its last seen state. The rail pulses when a session already on screen changes state; a session
    // appearing or the first load is not a change.
    property var seen_states: ({})
    onSessionsChanged: {
        const next = {};
        let changed = false;
        for (const s of root.sessions) {
            next[s.id] = s.state || "idle";
            if (root.seen_states[s.id] !== undefined && root.seen_states[s.id] !== next[s.id]) changed = true;
        }
        root.seen_states = next;
        if (changed && root.is_open) rail.fire();
    }

    function ensure_visible(i) {
        shelf_view.contentY = Shelves.scroll_to(root.shelving, i, shelf_view.contentY, shelf_view.height, root.line_height, root.shelf_gap);
    }

    // Follows the selection however it moves: not every assignment to it in the popup asks for a scroll.
    onSelectedChanged: root.ensure_visible(root.selected)

    property int laid_columns: 6
    onShelvingChanged: {
        if (root.columns === root.laid_columns) return;
        root.laid_columns = root.columns;
        root.ensure_visible(root.selected);
    }

    // Token counts read as save sizes: 142k becomes 142 KB.
    function size_text(n) {
        return Fmt.fmt_tokens(n).replace(/k$/, " KB").replace(/M$/, " MB");
    }

    Text {
        anchors.centerIn: parent
        visible: root.sessions.length === 0
        text: root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed"
        color: root.st.text_dim
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
    }

    FontMetrics {
        id: title_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-1)
    }

    // The state words and tally.
    FontMetrics {
        id: small_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-4)
        font.letterSpacing: 1
    }

    FontMetrics {
        id: count_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(2)
        font.weight: Font.Light
    }

    FontMetrics {
        id: age_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-5)
        font.letterSpacing: 1.2
    }

    Item {
        id: info
        visible: root.current !== null
        width: parent.width - 4
        height: info_col.implicitHeight + 16

        Block {
            anchors.fill: parent
            selected: true
        }

        ColumnLayout {
            id: info_col
            anchors.fill: parent
            anchors.margins: 8
            spacing: 3

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                // Two lines are always reserved so the grid below never shifts between sessions.
                Layout.preferredHeight: title_metrics.lineSpacing * 2
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: root.current ? (root.current.title || "Untitled") : ""
                color: Theme.fg_strong
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-1)
                font.weight: Font.Light
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: root.current ? (root.current.state || "idle").toUpperCase() + " · " + Fmt.age(root.current.since) : ""
                color: root.current ? Fmt.state_color(root.current.state, root.colors) : Theme.theme_primary_light
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-4)
                font.letterSpacing: 1
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideMiddle
                text: root.current ? (root.current.agent || "claude") + " · " + (root.current.project || "") + " · " + (root.current.where || "") : ""
                color: Theme.theme_primary_light
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-4)
                font.letterSpacing: 1
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: !root.has_context ? "No size data" : root.size_text(root.current.context_used) + " / " + root.size_text(root.current.context_window) + "   " + root.current.context_pct + "%"
                color: Theme.theme_primary_light
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-3)
                font.weight: Font.Light
            }

            GlowBar {
                Layout.fillWidth: true
                value: root.has_context ? root.current.context_pct / 100 : 0
                color: root.has_context ? Fmt.context_bar_color(root.current.context_pct, root.colors) : Theme.theme_primary_light
            }
        }
    }

    // Fixed above the shelves, so a state scrolled out of view still shows its count. A failed pick has none to show.
    GridLayout {
        id: tally
        readonly property real entry_width: Math.max(...root.state_words.map(x => root.text_width(small_metrics, x + "  00")))
        // Two by two once four across would run together.
        columns: tally.width > 0 && tally.width < tally.entry_width * 4 ? 2 : 4
        visible: root.pick_exit === 0
        anchors.top: info.visible ? info.bottom : parent.top
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        columnSpacing: 0
        rowSpacing: 0

        Repeater {
            model: Object.keys(root.counts)

            delegate: Text {
                required property string modelData
                readonly property int count: root.counts[modelData]
                Layout.fillWidth: true
                // Equal shares, whatever the words are.
                Layout.preferredWidth: 1
                horizontalAlignment: Text.AlignHCenter
                text: modelData.toUpperCase() + "  " + count
                color: count > 0 ? Fmt.state_color(modelData, root.colors) : root.st.text_dim
                opacity: count > 0 ? 1 : 0.6
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-4)
                font.letterSpacing: 1
            }
        }
    }

    Item {
        id: field
        visible: root.sessions.length > 0
        anchors.top: tally.visible ? tally.bottom : info.bottom
        anchors.topMargin: 6
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        clip: true

        Rail {
            id: rail
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
        }

        Flickable {
            id: shelf_view
            anchors.fill: parent
            anchors.leftMargin: rail.width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: Shelves.content_height(root.shelving, root.line_height, root.shelf_gap)
            onHeightChanged: root.ensure_visible(root.selected)

            readonly property real cell_width: Math.floor((width - root.label_width) / root.columns)

            Repeater {
                model: root.shelving.shelves

                delegate: Item {
                    id: shelf
                    required property var modelData
                    required property int index
                    readonly property string group: shelf.modelData.group

                    y: Shelves.line_top(shelf.modelData.first_line, shelf.index, root.line_height, root.shelf_gap)
                    width: shelf_view.contentWidth
                    height: shelf.modelData.line_count * root.line_height

                    Column {
                        x: root.label_x
                        y: Shelves.label_offset(shelf.y, shelf.modelData.line_count, shelf_view.contentY, root.line_height) + root.cube_top

                        Text {
                            text: shelf.group.toUpperCase()
                            color: Fmt.state_color(shelf.group, root.colors)
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                            font.letterSpacing: 1
                        }

                        Text {
                            text: shelf.modelData.count
                            color: Theme.fg_strong
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(2)
                            font.weight: Font.Light
                        }
                    }

                    // The shelf itself.
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Qt.alpha(Theme.theme_primary_light, 0.16)
                    }
                }
            }

            Repeater {
                model: root.sessions

                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property var place: root.shelving.places[cell.index] ?? ({ shelf: 0, line: 0, column: 0 })
                    readonly property bool is_selected: cell.index === root.selected
                    readonly property string sess_state: cell.modelData.state || "idle"
                    readonly property bool in_view: cell.y + cell.height > shelf_view.contentY && cell.y < shelf_view.contentY + shelf_view.height
                    // Nothing loops on battery, while hidden or while scrolled out of view.
                    readonly property bool animates: root.is_open && cell.in_view && PowerSource.on_ac

                    x: root.label_width + cell.place.column * shelf_view.cell_width
                    y: Shelves.line_top(cell.place.line, cell.place.shelf, root.line_height, root.shelf_gap)
                    width: shelf_view.cell_width
                    height: root.line_height

                    Loader {
                        id: bob
                        active: cell.animates && cell.sess_state === "waiting"
                        sourceComponent: Item {
                            property real lift
                            SequentialAnimation on lift {
                                loops: Animation.Infinite
                                NumberAnimation { to: -5; duration: 700; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 0; duration: 700; easing.type: Easing.InOutSine }
                            }
                        }
                    }

                    Loader {
                        id: turn
                        active: cell.animates && cell.is_selected
                        sourceComponent: Item {
                            property real angle
                            SequentialAnimation on angle {
                                loops: Animation.Infinite
                                NumberAnimation { to: 28; duration: 2600; easing.type: Easing.InOutSine }
                                NumberAnimation { to: -28; duration: 5200; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 0; duration: 2600; easing.type: Easing.InOutSine }
                            }
                        }
                    }

                    Item {
                        y: bob.item ? bob.item.lift : 0
                        width: parent.width
                        height: parent.height

                        SaveCube {
                            id: cube
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: root.cube_top
                            width: root.cube_size
                            letter: (cell.modelData.project || cell.modelData.title || "?").charAt(0)
                            color: Fmt.state_color(cell.modelData.state, root.colors)
                            selected: cell.is_selected
                            opacity: cell.sess_state === "idle" ? 0.45 : cell.sess_state === "running" ? 0.8 : 1

                            transform: Rotation {
                                origin.x: cube.width / 2
                                origin.y: cube.height / 2
                                axis { x: 0; y: 1; z: 0 }
                                angle: turn.item ? turn.item.angle : 0
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: cube.bottom
                            anchors.topMargin: root.age_gap
                            text: Fmt.age(cell.modelData.since)
                            color: cell.is_selected ? Theme.fg_strong : Theme.theme_primary_light
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-5)
                            font.letterSpacing: 1.2
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.on_select(cell.index);
                            root.on_activate(cell.modelData.id);
                        }
                    }
                }
            }
        }
    }
}
