import QtQuick
import qs.theme

// A button plate with its key caps and label, for a control reached by its own key. `strong` fills the plate for a
// view's main action.
VisorPlate {
    id: root

    property var keys: []
    property string label: ""
    property bool strong: false

    look: root.strong ? "on" : ""
    cut: 5 * root.u
    implicitHeight: Math.round(26 * root.u)

    Row {
        id: content
        anchors.centerIn: parent
        spacing: Math.round(4 * root.u)

        Row {
            id: caps
            anchors.verticalCenter: parent.verticalCenter
            visible: root.keys.length > 0
            spacing: Math.round(3 * root.u)

            Repeater {
                model: root.keys

                VisorKey {
                    required property string modelData
                    key: modelData
                }
            }
        }

        VisorText {
            anchors.verticalCenter: parent.verticalCenter
            size: 12
            tone: root.look === "on" ? "text" : "mid"
            text: root.label
            // What the caps leave inside the plate's cut corners; a longer name is elided, not run over the next plate.
            readonly property real room: root.width - 2 * root.cut - (caps.visible ? caps.width + content.spacing : 0)
            width: Math.max(0, Math.min(implicitWidth, room))
            elide: Text.ElideRight
        }
    }
}
