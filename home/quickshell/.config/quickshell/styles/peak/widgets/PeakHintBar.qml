import QtQuick
import qs.theme
import qs.ui.keys
import "../../../ui/keys/KeyHints.js" as KeyHints

// The hint bar's contents in Peak: the mode as an outlined box, every key as a key-capped button, grouped under small
// headings, and the footer keys (Esc, quit, help) as a last block, optionally after a vertical rule. The submap hint bar
// and the bar editor share it. Sizes to its content (`width`, `implicitHeight`) for HintPlate and the frame drawer; the
// caller centers it. Status lines go in as children and stack under the title in the box.
Item {
    id: root

    property string title: ""
    // Key groups as HintGroups takes them: [{ name, keys: [[cap, label], ...] }].
    property var groups: []
    // [cap, label] pairs for the block after the groups.
    property var footer: []
    // The width the bar may take; groups wrap into rows before it is exceeded.
    property real room: 1920
    // A 1px dim rule between the groups and the footer.
    property bool footer_rule: false
    default property alias lines: mode_block.lines

    readonly property int gap: 18
    readonly property bool has_footer: root.footer.length > 0
    // The width the footer block takes beside the groups, with its gap.
    readonly property real footer_room: root.has_footer ? footer_block.implicitWidth + root.gap : 0
    // The name box goes above the groups, on one line, when that saves the groups a row: on a narrow screen or with a
    // large font its column costs more than the line it takes on top.
    readonly property bool stacked: groups_view.fill(root.room - root.footer_room - root.mode_room(mode_block.stacked_width)).rows > groups_view.fill(root.room).rows

    // The room the mode box takes beside the groups, with its gap; none when the caller titles the bar itself.
    function mode_room(box_width) {
        return mode_block.visible ? box_width + root.gap : 0;
    }

    width: grid.width
    implicitHeight: grid.height

    Grid {
        id: grid
        columns: root.stacked ? 1 : root.has_footer ? 3 : 2
        columnSpacing: root.gap
        rowSpacing: 10
        verticalItemAlignment: Grid.AlignVCenter

        HintModeBlock {
            id: mode_block
            visible: root.title !== ""
            inline: root.stacked
            outlined: true
            title: root.title
        }
        HintGroups {
            id: groups_view
            groups: root.groups
            // Wraps whole groups before the bar outgrows the room.
            max_width: root.stacked ? root.room : root.room - root.footer_room - root.mode_room(mode_block.width)
            key_delegate: peak_key
        }
        Row {
            id: footer_block
            visible: root.has_footer
            spacing: root.gap
            Rectangle {
                visible: root.footer_rule
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 22
                color: Qt.alpha(Style.text_fg, 0.4)
            }
            Row {
                spacing: 6
                Repeater {
                    model: root.footer
                    KeyedButton {
                        required property var modelData
                        key: KeyHints.with_glyphs(modelData[0])
                        label: modelData[1]
                    }
                }
            }
        }
    }

    Component {
        id: peak_key
        KeyedButton {
            id: key_button
            // Filled in by the HintGroups loader.
            property var pair: ["", ""]
            key: KeyHints.with_glyphs(key_button.pair[0])
            label: key_button.pair[1]
        }
    }
}
