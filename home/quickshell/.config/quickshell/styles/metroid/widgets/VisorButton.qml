import QtQuick
import qs.theme

// A button plate with its key caps and label, for a control reached by its own key. `toggle` "on" or "off" adds the
// state pip (and fills the plate when on); `strong` fills the plate for a view's main action; `dim` greys a key that
// does nothing right now without moving the row.
VisorPlate {
    id: root

    property var keys: []
    property string label: ""
    property string toggle: ""
    property bool strong: false
    property bool danger: false
    property bool dim: false

    look: root.danger ? "danger" : root.strong || root.toggle === "on" ? "on" : ""
    cut: 5 * root.u
    opacity: root.dim ? 0.38 : 1
    // A dimmed control's key does nothing, so a click must not either.
    enabled: !root.dim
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
                    danger: root.danger
                }
            }
        }

        VisorPip {
            id: pip
            anchors.verticalCenter: parent.verticalCenter
            visible: root.toggle !== ""
            on: root.toggle === "on"
            lit_color: root.danger ? root.colors.red : root.colors.text
        }

        VisorText {
            anchors.verticalCenter: parent.verticalCenter
            size: 12
            tone: root.danger ? "red" : root.look === "on" ? "text" : "mid"
            text: root.label
            // What the caps and pip leave inside the plate's cut corners; a longer name is elided, not run over the next plate.
            readonly property real room: root.width - 2 * root.cut - (caps.visible ? caps.width + content.spacing : 0) - (pip.visible ? pip.width + content.spacing : 0)
            width: Math.max(0, Math.min(implicitWidth, room))
            elide: Text.ElideRight
        }
    }
}
