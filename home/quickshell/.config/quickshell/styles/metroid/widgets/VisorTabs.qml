pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import "Visor.js" as Visor

// A row of tab plates, the current one filled, led by the cap of the key that switches them. A tab is
// { label, keys, weight, danger }, all but the label optional: `keys` for a tab with a key of its own, `weight` for its
// share of the width, and `danger` to draw it red while it is not the current one.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property real u: Visor.unit(root.st.font_size)

    property var tabs: []
    property int current: 0
    property string cap: ""

    signal picked(int index)

    readonly property real gap: 4 * root.u
    readonly property real lead: root.cap !== "" ? cap_key.width + 6 * root.u : 0
    readonly property real weights: root.tabs.reduce((sum, t) => sum + (t.weight || 1), 0)
    readonly property real part: (root.width - root.lead - root.gap * Math.max(0, root.tabs.length - 1)) / Math.max(1, root.weights)

    implicitHeight: Math.round(26 * root.u)

    VisorKey {
        id: cap_key
        visible: root.cap !== ""
        anchors.verticalCenter: parent.verticalCenter
        key: root.cap
    }

    Row {
        x: root.lead
        spacing: root.gap

        Repeater {
            model: root.tabs

            VisorButton {
                required property var modelData
                required property int index
                width: root.part * (modelData.weight || 1)
                height: root.height
                keys: modelData.keys || []
                label: modelData.label
                strong: index === root.current
                danger: !!modelData.danger && index !== root.current
                onActivated: root.picked(index)
            }
        }
    }
}
