import QtQuick
import qs.theme
import qs.ui.frames
import qs.ui.gauges

// A segmented meter with two extras on a single cell: `hot` brightens the last lit one (the reading), and `mark`
// outlines another value on the same scale (gusts, feels-like).
Item {
    id: root

    property int count: 10
    property int first_lit: 0
    property int last_lit: -1
    property bool vertical: true
    property bool hot: false
    property int mark: -1
    property color on_color: Style.meter_on
    property real gap: 2

    // The cell a value falls in on a scale of `count` cells.
    function cell_of(value, low, high) {
        return Math.max(0, Math.min(root.count - 1, Math.round((value - low) / Math.max(0.001, high - low) * (root.count - 1))));
    }

    component Spot: Item {
        property int cell: 0

        x: root.vertical ? 0 : cell * bar.step
        y: root.vertical ? root.height - cell * bar.step - height : 0
        width: root.vertical ? root.width : Math.max(1, bar.step - root.gap)
        height: root.vertical ? Math.max(1, bar.step - root.gap) : root.height
    }

    SegBar {
        id: bar
        anchors.fill: parent
        vertical: root.vertical
        count: root.count
        gap: root.gap
        first_lit: root.first_lit
        last_lit: root.last_lit
        on_color: root.on_color
        off_color: Style.meter_off
    }

    Spot {
        visible: root.hot && root.last_lit >= root.first_lit
        cell: root.last_lit

        Rectangle {
            anchors.fill: parent
            color: Qt.lighter(root.on_color, 1.45)
        }
    }

    Spot {
        visible: root.mark >= 0
        cell: Math.max(0, root.mark)

        DashedOutline {
            anchors.fill: parent
            color: Style.text_fg
        }
    }
}
