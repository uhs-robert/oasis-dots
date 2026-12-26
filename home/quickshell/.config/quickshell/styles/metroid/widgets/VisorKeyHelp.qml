pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui
import "Visor.js" as Visor

// The `?` key list of a visor view: this menu's keys, then the general ones, over BACK, SCROLL and CLOSE plates. It
// steps by whole rows. The popup's KeyHelp owns the keys and hands it the entries, each { key, desc }.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property real u: Visor.unit(root.st.font_size)

    property var own_entries: []
    property var general_entries: []
    // The line at the top of the list; move() keeps it in range.
    property int first: 0

    signal back()
    signal close_requested()

    readonly property var lines: {
        const out = [];
        const section = (label, entries) => {
            if (entries.length === 0) return;
            out.push({ label: label });
            for (const e of entries) out.push({ keys: Visor.help_caps(e.key), desc: e.desc });
        };
        section("THIS MENU", root.own_entries);
        section("GENERAL", root.general_entries);
        return out;
    }
    readonly property int line_count: root.lines.length
    readonly property var placed: {
        const out = [];
        for (let i = 0; i < repeater.count; i++) {
            const item = repeater.itemAt(i) as Line;
            if (item) out.push({ top: item.y + item.lead, bottom: item.y + item.height - item.trail, row: item.is_row });
        }
        return out;
    }
    readonly property real list_height: root.placed.length > 0 ? root.placed[root.placed.length - 1].bottom : 0
    // The drawn list is 236 px before it scrolls, so a long list does not make a tall popup.
    readonly property real list_limit: 236 * root.u
    readonly property real slot: 18 * root.u
    readonly property real key_room: 34 * root.u
    readonly property real content_height: Math.min(root.list_height, root.list_limit) + (root.list_height > root.list_limit ? root.slot : 0) + root.key_room
    readonly property var shown: Visor.help_window(root.placed, root.first, root.height - root.key_room, root.slot)
    readonly property bool scrolls: root.shown.max_first > 0
    readonly property var meter: {
        if (!root.scrolls) return null;
        const run = Visor.list_window(root.shown.first, root.shown.last - root.shown.first + 1, root.line_count);
        return { label: "LIST", from: run.from, to: run.to };
    }

    function move(delta) {
        root.first = Math.max(0, Math.min(root.shown.max_first, root.shown.first + delta));
    }

    component Line: Item {
        id: line
        required property var modelData
        required property int index
        readonly property bool is_row: line.modelData.keys !== undefined
        // Space above a heading that follows rows, and the gap under each line.
        readonly property real lead: !line.is_row && line.index > 0 ? 6 * root.u : 0
        readonly property real trail: (line.is_row ? 2 : 4) * root.u

        width: root.width
        height: line.lead + line.trail + (line.is_row ? Math.max(22 * root.u, desc.implicitHeight + 4 * root.u) : 16 * root.u)
        opacity: line.index >= root.shown.first && line.index <= root.shown.last ? 1 : 0

        VisorSection {
            visible: !line.is_row
            y: line.lead
            width: line.width
            label: line.modelData.label ?? ""
        }

        Row {
            id: caps
            x: 2 * root.u
            y: (line.height - line.trail - height) / 2
            spacing: 3 * root.u

            Repeater {
                model: line.modelData.keys ?? []

                VisorKey {
                    required property string modelData
                    key: modelData
                }
            }
        }

        VisorText {
            id: desc
            x: Math.max(96 * root.u, caps.x + caps.width + 8 * root.u)
            y: (line.height - line.trail - height) / 2
            width: line.width - x
            wrapMode: Text.WordWrap
            size: 13
            text: line.modelData.desc ?? ""
        }
    }

    Item {
        y: root.shown.above > 0 ? root.slot : 0
        width: root.width
        height: root.shown.last >= 0 ? root.placed[root.shown.last].bottom - root.placed[root.shown.first].top : 0
        clip: true

        Column {
            y: root.shown.last >= 0 ? -root.placed[root.shown.first].top : 0

            Repeater {
                id: repeater
                model: root.lines
                delegate: Line {}
            }
        }
    }

    VisorText {
        visible: root.shown.above > 0
        anchors.horizontalCenter: parent.horizontalCenter
        size: 12
        tone: "soft"
        baseline_at: 11 * root.u
        text: "\u25B2 " + root.shown.above + " ABOVE"
    }

    VisorText {
        visible: root.shown.more > 0
        anchors.horizontalCenter: parent.horizontalCenter
        size: 12
        tone: "soft"
        baseline_at: root.height - root.key_room - 7 * root.u
        text: "\u25BC " + root.shown.more + " MORE"
    }

    Row {
        id: plates
        anchors.bottom: parent.bottom
        spacing: 4 * root.u
        readonly property real plate_width: (root.width - 2 * spacing) / 3

        VisorButton {
            width: plates.plate_width
            keys: ["?"]
            label: "BACK"
            strong: true
            onActivated: root.back()
        }

        VisorButton {
            width: plates.plate_width
            keys: ["j", "k"]
            label: "SCROLL"
            dim: !root.scrolls
            onActivated: root.move(root.shown.first < root.shown.max_first ? 1 : -root.line_count)
        }

        VisorButton {
            width: plates.plate_width
            keys: ["q"]
            label: "CLOSE"
            onActivated: root.close_requested()
        }
    }

    WheelStepper {
        id: wheel_stepper
    }

    // A MouseArea rather than a WheelHandler for the scroll phase, which tells a touchpad's pixels from a wheel's.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            const swipe = wheel_stepper.swipe_pixels(wheel);
            const delta = swipe.x !== 0 || swipe.y !== 0 ? swipe : wheel.angleDelta;
            if (Math.abs(delta.x) > Math.abs(delta.y)) return;
            // Wheel down reports a negative delta and moves down the list.
            const notches = wheel_stepper.consume_event(wheel);
            if (notches !== 0) root.move(-notches);
        }
    }
}
