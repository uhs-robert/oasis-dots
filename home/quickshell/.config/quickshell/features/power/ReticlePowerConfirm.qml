import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme

// Reticle's confirm view: two tall tiles, the action (y) and Cancel (n), over an optional question line. It is a view
// inside PowerConfirm, which keeps the keys and the confirm and cancel sounds, so the Power popup, the confirm card
// and the Start menu all draw it. `action` names a Power action; a `question` replaces the action's wording.
ColumnLayout {
    id: root

    property string action: ""
    property bool in_grid: false
    property string question: ""
    property string yes_label: ""
    property string no_label: "Cancel"
    property string no_hint: "Keep session"
    // The action tile's wording for each Power action.
    readonly property var hints: ({ lock: "Yes, lock", logout: "Yes, log out", reboot: "Yes, restart", poweroff: "Yes, shut down" })

    signal confirmed()
    signal cancelled()

    spacing: Math.round(Style.px(8))

    Text {
        Layout.fillWidth: true
        visible: root.question !== ""
        wrapMode: Text.Wrap
        text: root.question
        color: Style.text_fg
        font.family: Style.font_family
        font.pixelSize: Style.fs(0)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        KeyedButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            tall: true
            in_grid: root.in_grid
            focused: true
            key: "y"
            glyph: root.question !== "" ? "\u{f012c}" : Power.glyphs[root.action] || ""
            label: root.question !== "" ? "Yes" : root.yes_label !== "" ? root.yes_label : (Power.labels[root.action] || "Confirm") + "?"
            hint: root.question !== "" ? "" : root.hints[root.action] || ""
            edge: root.question !== "" ? "transparent" : Power.color(root.action, Style) || "transparent"
            onActivated: root.confirmed()
        }

        KeyedButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            tall: true
            in_grid: root.in_grid
            key: "n"
            glyph: "\u{f0156}"
            label: root.question !== "" ? "No" : root.no_label
            hint: root.question !== "" ? "" : root.no_hint
            onActivated: root.cancelled()
        }
    }
}
