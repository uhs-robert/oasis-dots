import QtQuick
import qs.theme

// The icon run of an AnimatedCell: an AnimatedIcon per window, closing ones included, then the "+N". The look gives the
// `delegate`, places the run by its `length` and styles `more`. Places are worked out here rather than by a
// positioner, whose sizes come a frame late.
Item {
    id: root

    required property Item cell
    property alias delegate: icons.delegate
    readonly property alias more: more_text
    readonly property alias count: icons.count
    // The room "+N" takes along the run, the gap after it included.
    property real more_room: 14
    property int more_ms: root.cell.look.room_ms

    readonly property bool upright: root.cell.look.vertical
    readonly property bool more_on: root.cell.capped && root.cell.extra > 0
    property int revision: 0
    // Where each icon starts, and last where "+N" does.
    readonly property var starts: {
        root.revision;
        const starts = [];
        let next = 0;
        for (let i = 0; i < icons.count; i++) {
            const icon = root.icon_at(i);
            starts.push(next);
            next += icon ? icon.along : 0;
        }
        return starts.concat(next);
    }
    readonly property real length: Math.max(0, root.starts[root.starts.length - 1] + more_progress.value * root.more_room - root.cell.look.icon_gap)

    // Goes by each icon's own `index`, and reads `revision`: itemAt alone would leave a binding with the icon from
    // before a change, and the Repeater says nothing when icons only change places.
    function icon_at(index) {
        root.revision;
        for (let i = 0; i < icons.count; i++) {
            const icon = icons.itemAt(i);
            if (icon && icon.index === index) return icon;
        }
        return null;
    }

    // Above the cell's click area, or the icons could not be clicked.
    z: 2
    width: root.upright ? root.cell.look.glyph : root.length
    height: root.upright ? root.length : root.cell.look.glyph

    onMore_onChanged: more_progress.run(root.more_on ? 1 : 0, root.more_ms)
    Component.onCompleted: more_progress.value = root.more_on ? 1 : 0

    Progress {
        id: more_progress
        live: root.cell.look.live
        easing.type: root.cell.look.room_easing
    }

    Repeater {
        id: icons
        model: root.cell.icon_keys.model
        onItemAdded: root.revision++
        onItemRemoved: root.revision++
    }

    Text {
        id: more_text
        readonly property real start: root.starts[root.starts.length - 1]
        visible: opacity > 0
        opacity: more_progress.value
        x: root.upright ? 0 : more_text.start
        y: root.upright ? more_text.start : 0
        width: root.upright ? root.cell.look.glyph : root.more_room
        height: root.upright ? root.more_room : root.cell.look.glyph
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        // At least 1, so the mark does not read "+0" on its way out.
        text: "+" + Math.max(1, root.cell.extra)
        color: Style.bar_fg
        font.family: Style.bar_font_family
        font.pixelSize: 11
    }
}
