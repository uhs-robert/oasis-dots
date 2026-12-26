pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import "Visor.js" as Visor
import "../../../ui/frames/PanelCuts.js" as Cuts

// What the popup frame draws round a visor view: the heading above the column and the side tick meters. Fills the frame.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property real u: Visor.unit(root.st.font_size)

    property string title: ""
    // A side's meter: { label, from, to, hot }, each field optional, or null for a bare side.
    property var left_meter: null
    property var right_meter: null
    property string variant: "visor"
    property string side: ""
    property bool flip: false
    property real column_width: 0

    readonly property var pads: Visor.pads(root.variant, root.flip)
    readonly property real ticks_top: (root.pads.head - 5) * root.u
    readonly property real ticks_bottom: root.height - (root.pads.foot + 4) * root.u

    // Where the ticks' outer end stands at y on the left side: 3 px inside the rim, which only the visor leans.
    function inset_at(y) {
        const lean = root.variant === "visor" ? Cuts.brow_lean_at(root.height, y, root.u, root.side, root.flip) : 0;
        return lean + (root.variant === "drawer" ? 4 : 3) * root.u;
    }

    VisorHeading {
        x: (root.width - width) / 2
        y: (root.pads.head - 28) * root.u
        width: root.column_width
        title: root.title
        left_label: root.left_meter?.label ?? ""
        right_label: root.right_meter?.label ?? ""
    }

    Repeater {
        model: [-1, 1]

        Loader {
            id: meter_loader
            required property int modelData
            readonly property var meter: meter_loader.modelData < 0 ? root.left_meter : root.right_meter

            active: !!meter_loader.meter && meter_loader.meter.from !== undefined
            y: root.ticks_top
            width: root.width
            height: Math.max(0, root.ticks_bottom - root.ticks_top)

            sourceComponent: VisorTicks {
                readonly property bool is_left: meter_loader.modelData < 0
                inward: is_left ? 1 : -1
                top_x: is_left ? root.inset_at(root.ticks_top) : root.width - root.inset_at(root.ticks_top)
                bottom_x: is_left ? root.inset_at(root.ticks_bottom) : root.width - root.inset_at(root.ticks_bottom)
                from: meter_loader.meter?.from ?? 0
                to: meter_loader.meter?.to ?? 0
                hot: !!meter_loader.meter?.hot
            }
        }
    }
}
