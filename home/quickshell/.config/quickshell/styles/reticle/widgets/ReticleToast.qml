import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.keys
import qs.ui.frames
import "../../../features/notifications/NotificationActionKind.js" as ActionKind

// Reticle's toast face: a mini bracket popup with a title strip (app, level chip), the summary and body, and a row of
// keyed buttons (Open, Dismiss, then one per app action) with the time. It is a view: NotificationToastCard owns the
// entry, the timer and the close animation and listens to the three signals. In the screen-frame drawer the card has no
// brackets of its own, so the stack reads as cards split by rules; floating, each card is bracketed and filled.
Item {
    id: root

    property string app_name: ""
    property string summary: ""
    // Cleaned StyledText, empty for none.
    property string body: ""
    // "normal", "low" or "critical".
    property string level: "normal"
    // The app's own actions, each with a `text`; the digit keys 1 to 9 invoke them.
    property var actions: []
    property string relative_time: ""
    property bool selected: false
    // The cursor is over the card: it gets the outline but not the tint or the focus.
    property bool hovered: false
    // -1 is Open, 0.. the actions.
    property int focused_action: -1
    property bool in_drawer: false
    // Inverse-selection styles repaint a selected card's text in one color, as CardSlot does.
    readonly property bool inverted: root.selected && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : Style.text_fg
    readonly property color muted: root.inverted ? Style.selection_fg : Style.text_muted
    readonly property bool critical: root.level === "critical"
    readonly property color chip_color: root.inverted ? Style.selection_fg : root.critical ? Style.pal.error : Style.text_accent
    readonly property real gutter: Style.px(12)

    signal open()
    signal dismiss()
    signal action(int index)

    implicitHeight: column.implicitHeight + root.gutter * 2

    Rectangle {
        anchors.fill: parent
        color: root.selected ? Style.selection_bg : root.in_drawer ? "transparent" : Style.frame_color
    }

    CornerBrackets {
        anchors.fill: parent
        visible: !root.in_drawer
        all_corners: true
        inset: 0
        color: root.selected || root.hovered ? Style.text_accent : Qt.alpha(Style.text_fg, 0.4)
    }

    // The accent outline of the selected card, the Reticle selection convention.
    Rectangle {
        anchors.fill: parent
        visible: (root.selected || root.hovered) && Style.selection_solid
        color: "transparent"
        border.width: 1
        border.color: Style.selection_border
    }

    Rectangle {
        visible: root.critical
        width: 2
        height: parent.height
        color: Style.pal.error
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: root.gutter
        spacing: Style.px(8)

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: strip.implicitHeight + Style.px(10)
            color: Style.title_strip

            RowLayout {
                id: strip
                anchors.fill: parent
                anchors.leftMargin: Style.px(10)
                anchors.rightMargin: Style.px(6)
                spacing: Style.px(10)

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    text: root.app_name
                    color: root.ink
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-3)
                    font.letterSpacing: 2
                    font.capitalization: Font.AllUppercase
                }

                Rectangle {
                    implicitWidth: chip_label.implicitWidth + Style.px(14)
                    implicitHeight: chip_label.implicitHeight + Style.px(4)
                    color: "transparent"
                    border.width: 1
                    border.color: root.chip_color

                    Text {
                        id: chip_label
                        anchors.centerIn: parent
                        text: root.critical ? "CRITICAL" : root.level === "low" ? "LOW" : "NEW"
                        color: root.chip_color
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-4)
                        font.letterSpacing: 2
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            maximumLineCount: 2
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            // Text defaults to AutoText, which would render a summary like "<img ...>" as rich text.
            textFormat: Text.PlainText
            text: root.summary
            color: root.ink
            font.family: Style.title_font_family
            font.pixelSize: Style.fs(2)
        }

        Text {
            visible: root.body !== ""
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            maximumLineCount: 3
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            // StyledText (unlike RichText) elides correctly; the caller has cleaned the body to b, i, u, a and br.
            textFormat: Text.StyledText
            text: root.body
            color: root.muted
            font.family: Style.font_family
            font.pixelSize: Style.fs(-1)
            lineHeight: 1.2
            lineHeightMode: Text.ProportionalHeight
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Style.px(2)
            spacing: Style.px(8)

            Flow {
                id: buttons
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.px(8)

                KeyedButton {
                    key: "Enter"
                    label: "Open"
                    focused: root.selected && root.focused_action === -1
                    onActivated: root.open()
                }

                KeyedButton {
                    key: "D"
                    label: "Dismiss"
                    onActivated: root.dismiss()
                }

                Repeater {
                    model: root.actions

                    KeyedButton {
                        id: action_button
                        required property var modelData
                        required property int index
                        // Only nine digit keys exist; a tenth action stays reachable with h and l and the mouse.
                        key: action_button.index < 9 ? String(action_button.index + 1) : ""
                        label: action_button.modelData.text
                        max_width: buttons.width
                        readonly property string kind: ActionKind.classify(action_button.modelData.identifier, action_button.modelData.text)
                        // Green for an accepting action, red for a refusing one, plain otherwise.
                        edge: action_button.kind === "positive" ? Style.pal.green : action_button.kind === "negative" ? Style.pal.red : "transparent"
                        focused: root.selected && root.focused_action === action_button.index
                        onActivated: root.action(action_button.index)
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignBottom
                text: root.relative_time
                color: root.muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-3)
                font.letterSpacing: 1
            }
        }
    }
}
