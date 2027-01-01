import QtQuick
import Quickshell
import qs.theme
import "Switching.js" as Switching

// A cell's app icons: at most `cap` and a "+N" mark at rest, every icon when `open`. The icons past the cap sit in their
// final places and fade in as the run makes room, so none crosses another or the next cell. A look that stacks or
// folds its icons overrides `spot` and `more_spot`.
Item {
    id: root

    required property Item cell
    property real open: root.cell.open
    property real size: root.cell.look.glyph
    property real gap: root.cell.look.icon_gap
    property int cap: 4
    readonly property bool upright: root.cell.look.vertical
    // The room the mark takes along the run, at least `more_room` and never less than a wide font needs.
    property real more_room: 13
    property real more_size: root.upright ? root.cell.look.number_line : Math.max(root.more_room, Math.ceil(more.implicitWidth) + 2)
    property color more_color: root.cell.look.bar_ink(root.cell)
    // Drawn beneath each icon, e.g. a plate.
    property Component underlay: null

    readonly property int count: root.cell.count
    readonly property int extra: Math.max(0, root.count - root.cap)
    readonly property real step: root.size + root.gap
    // The mark's own text, for a look that sizes its room differently.
    readonly property real more_width: more.implicitWidth
    readonly property var lengths: Switching.run_lengths(root.count, root.size, root.gap, root.cap, root.more_size)
    readonly property real length: Switching.mix(root.lengths.capped, root.lengths.full, root.open)

    // Where icon `index` goes, and how large.
    property var spot: index => ({ x: root.upright ? 0 : index * root.step, y: root.upright ? index * root.step : 0, size: root.size })
    property var fade: index => index < root.cap ? 1 : Math.min(Switching.clamp(root.open * 2 - 1, 0, 1), Switching.clamp((root.length - index * root.step) / root.size, 0, 1))
    property var more_spot: () => Qt.rect(root.upright ? 0 : root.cap * root.step, root.upright ? root.cap * root.step : 0, root.upright ? root.size : root.more_size, root.upright ? root.more_size : root.size)
    // The mark is gone before the first icon past the cap appears where it was.
    property real more_opacity: Switching.clamp(1 - root.open * 2, 0, 1)

    implicitWidth: root.upright ? root.size : root.length
    implicitHeight: root.upright ? root.length : root.size
    z: 2

    // The icon is a host type this file cannot name, so it is set up through an untyped parameter. It outlives a window
    // that closes before it in the run, so its place is read from its own live `index`.
    function bind_icon(icon) {
        icon.glyph = Qt.binding(() => root.spot(icon.index).size);
        icon.x = Qt.binding(() => root.spot(icon.index).x);
        icon.y = Qt.binding(() => root.spot(icon.index).y);
        icon.opacity = Qt.binding(() => root.fade(icon.index));
        // An item at opacity 0 would still take clicks.
        icon.visible = Qt.binding(() => root.fade(icon.index) > 0);
        if (root.underlay) root.underlay.createObject(icon, { icon: icon });
    }

    Repeater {
        model: ScriptModel {
            values: root.cell.addresses
        }
        delegate: root.cell.look.host.row_icon
        onItemAdded: (index, item) => root.bind_icon(item)
    }

    Text {
        id: more
        readonly property rect place: root.more_spot()
        visible: root.extra > 0 && opacity > 0
        opacity: root.more_opacity
        x: more.place.x
        y: more.place.y
        width: more.place.width
        height: more.place.height
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: "+" + root.extra
        color: root.more_color
        font.family: Style.bar_font_family
        font.bold: true
        font.pixelSize: root.cell.look.number_size
    }
}
