pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.styles.metroid.widgets
import "../../styles/metroid/widgets/Visor.js" as Visor

// The Start menu's visor view: Apps and Settings, the four session entries, and in their place the question one of
// those asks. A view over StartPopup's state: `selected` counts the two launch rows first, and the popup keeps the keys.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property var labels: []
    property var glyphs: []
    property int selected: 0
    property bool confirm: false
    // The Power action the question is about, "" on a launch row.
    property string action: ""
    // The popup's search line takes the status line's place.
    property bool searching: false

    // False for the system's double-click interval after a question opens. It takes the list's place under the pointer
    // and the keys, so the second half of a double-click or double Enter on an entry would otherwise answer it.
    property bool armed: false

    onConfirmChanged: {
        root.armed = false;
        if (root.confirm) arm.restart();
        else arm.stop();
    }

    Timer {
        id: arm
        interval: Qt.styleHints.mouseDoubleClickInterval
        onTriggered: root.armed = true
    }

    signal picked(int index)
    signal confirmed()
    signal cancelled()

    // Lock ends nothing, so its question is not drawn as destructive.
    readonly property bool destructive: root.action !== "" && root.action !== "lock"
    readonly property var yes_labels: ({ lock: "YES, LOCK", logout: "YES, LOG OUT", reboot: "YES, RESTART", poweroff: "YES, SHUT DOWN" })

    implicitHeight: root.confirm ? question.height : list.height

    Item {
        id: list
        visible: !root.confirm
        width: parent.width
        height: (root.searching ? 266 : 252) * root.u

        Repeater {
            model: root.labels.length

            Item {
                id: entry
                required property int index

                readonly property bool launch: entry.index < 2
                readonly property bool chosen: entry.index === root.selected
                // Logout, Reboot and Power Off end the session.
                readonly property bool ends: entry.index > 2
                readonly property color ink: entry.chosen ? root.colors.ink : entry.ends ? root.colors.red : root.colors.text

                y: (entry.launch ? entry.index * 34 : 92 + (entry.index - 2) * 36) * root.u
                width: list.width
                height: 30 * root.u

                VisorPlate {
                    anchors.fill: parent
                    visible: entry.chosen || entry.ends
                    look: entry.chosen ? "cursor" : "danger"
                }

                Rectangle {
                    visible: !entry.chosen && !entry.ends
                    y: parent.height + (entry.launch ? 2 : 3) * root.u
                    width: parent.width
                    height: 1
                    color: root.colors.hair
                    opacity: 0.45
                }

                Rectangle {
                    anchors.fill: parent
                    visible: mouse.containsMouse && !entry.chosen
                    color: Qt.alpha(root.colors.mid, 0.1)
                }

                VisorText {
                    x: 18 * root.u - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    size: 16
                    color: entry.ink
                    text: root.glyphs[entry.index] || ""
                }

                VisorText {
                    x: 36 * root.u
                    // Stops short of the step squares, or of the key cap on a launch row.
                    width: entry.width - x - (entry.launch ? 30 : 104) * root.u
                    baseline_at: 20 * root.u
                    color: entry.ink
                    elide: Text.ElideRight
                    text: root.labels[entry.index] || ""
                }

                // Where this entry stands among the four that h and l walk.
                Repeater {
                    model: entry.launch ? 0 : 4

                    Rectangle {
                        id: step
                        required property int index
                        readonly property bool here: step.index === entry.index - 2

                        x: entry.width - (100 - step.index * 15) * root.u
                        y: 9 * root.u
                        width: 11 * root.u
                        height: 12 * root.u
                        color: step.here ? entry.ink : "transparent"
                        border.width: step.here ? 0 : 1.1
                        border.color: entry.chosen || entry.ends ? Qt.alpha(entry.ink, 0.45) : root.colors.hair
                    }
                }

                VisorKey {
                    x: entry.width - 16 * root.u - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    key: String(entry.index + 1)
                    on_cursor: entry.chosen
                    danger: entry.ends && !entry.chosen
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.picked(entry.index)
                }
            }
        }

        VisorSection {
            y: 72 * root.u
            width: parent.width
            label: "SESSION"
            note: "h l STEP"
        }

        VisorText {
            visible: !root.searching
            anchors.horizontalCenter: parent.horizontalCenter
            size: 12
            tone: "soft"
            baseline_at: 250 * root.u
            text: "EACH OF THE FOUR ASKS  y / n"
        }
    }

    Item {
        id: question
        visible: root.confirm
        width: parent.width
        height: 140 * root.u

        VisorPlate {
            width: parent.width
            height: 74 * root.u
            cut: 8 * root.u
            look: root.destructive ? "danger" : ""

            VisorText {
                x: 38 * root.u - width / 2
                anchors.verticalCenter: parent.verticalCenter
                size: 30
                tone: root.destructive ? "red" : "text"
                text: root.glyphs[root.selected] || ""
            }

            VisorText {
                x: 72 * root.u
                width: parent.width - x - 8 * root.u
                size: 19
                tone: root.destructive ? "red" : "text"
                digits: true
                weight: 600
                baseline_at: 36 * root.u
                elide: Text.ElideRight
                text: (root.labels[root.selected] || "").toUpperCase() + "?"
            }

            VisorText {
                x: 72 * root.u
                width: parent.width - x - 8 * root.u
                size: 12
                tone: root.destructive ? "red_soft" : "soft"
                baseline_at: 56 * root.u
                elide: Text.ElideRight
                text: root.destructive ? "Open work is not saved" : "The session stays open"
            }
        }

        VisorButton {
            y: 84 * root.u
            width: parent.width
            keys: ["y", "Enter"]
            label: root.yes_labels[root.action] || ""
            danger: root.destructive
            strong: !root.destructive
            // Disabled rather than ignored in the handler: a press that lands early never turns into a click.
            enabled: root.armed
            onActivated: root.confirmed()
        }

        VisorButton {
            y: 114 * root.u
            width: parent.width
            keys: ["n", "Esc"]
            label: "CANCEL · KEEP SESSION"
            onActivated: root.cancelled()
        }
    }
}
