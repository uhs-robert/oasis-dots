import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.keys
import "../../../features/notifications/NotificationActionKind.js" as ActionKind

// One notification in the Reticle center: the summary and its time over a one-line body, split from the next by a rule. A
// selected note shows the accent outline and, when the app gave actions, a button for each (no key caps: the digit keys
// there pick tabs). An unread note has an accent block before its summary and a critical one an error-colored edge.
Item {
    id: root

    property string summary: ""
    property string body: ""
    property string meta: ""
    property bool unread: false
    property bool critical: false
    property bool selected: false
    property var actions: []
    // -1 is the note itself; 0.. the actions.
    property int focused_action: -1
    readonly property bool inverted: root.selected && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : Style.text_fg
    readonly property color muted: root.inverted ? Style.selection_fg : Style.text_muted

    signal clicked()
    signal action(int index)

    implicitHeight: column.implicitHeight + Style.px(18)

    Rectangle {
        anchors.fill: parent
        color: root.selected ? Style.selection_bg : "transparent"
        border.width: root.selected && Style.selection_solid ? 1 : 0
        border.color: Style.selection_border
    }

    Rectangle {
        visible: root.critical
        width: 2
        height: parent.height
        color: Style.pal.error
    }

    Rectangle {
        visible: !root.selected
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Style.hairline_dim
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.clicked()
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.leftMargin: Style.px(22)
        anchors.rightMargin: Style.px(12)
        anchors.topMargin: Style.px(9)
        anchors.bottomMargin: Style.px(9)
        spacing: Style.px(4)

        RowLayout {
            Layout.fillWidth: true
            spacing: Style.px(8)

            Rectangle {
                visible: root.unread
                implicitWidth: Style.px(5)
                implicitHeight: Style.px(5)
                color: root.inverted ? Style.selection_fg : Style.text_accent
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.summary
                color: root.ink
                font.family: Style.font_family
                font.pixelSize: Style.fs(-1)
            }

            Text {
                // Bounded so a long app name never pushes the summary out.
                Layout.maximumWidth: Math.round(root.width * 0.4)
                elide: Text.ElideRight
                text: root.meta
                color: root.muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-3)
            }
        }

        Text {
            visible: root.body !== ""
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            maximumLineCount: 1
            elide: Text.ElideRight
            // StyledText (unlike RichText) elides correctly; the caller has cleaned the body to b, i, u, a and br.
            textFormat: Text.StyledText
            text: root.body
            color: root.muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }

        Flow {
            id: buttons
            visible: root.selected && root.actions.length > 0
            Layout.fillWidth: true
            Layout.topMargin: Style.px(3)
            spacing: Style.px(8)

            Repeater {
                model: root.actions

                KeyedButton {
                    id: action_button
                    required property var modelData
                    required property int index
                    label: action_button.modelData.text
                    max_width: buttons.width
                    readonly property string kind: ActionKind.classify(action_button.modelData.identifier, action_button.modelData.text)
                    // Green for an accepting action, red for a refusing one, plain otherwise.
                    edge: action_button.kind === "positive" ? Style.pal.green : action_button.kind === "negative" ? Style.pal.red : "transparent"
                    focused: root.focused_action === action_button.index
                    onActivated: root.action(action_button.index)
                }
            }
        }
    }
}
