import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme
import qs.features.audio
import qs.styles.reticle.widgets as Reticle

// Reticle's notification center body (board variant C): Do Not Disturb and Clear all, the tab buttons, the apps with their
// count boxes (the chosen app open in place) and the sort toggle. The popup owns the keys, the rows and the header strip;
// this is a view over `popup.reticle_rows` and `popup.reticle_cursor`.
ColumnLayout {
    id: root

    required property var popup
    property alias list: row_list

    spacing: Style.px(10)

    function scroll_to_cursor() {
        row_list.positionViewAtIndex(root.popup.reticle_cursor, ListView.Contain);
    }

    // The same coarse age as the toasts.
    function age(ms) {
        const s = Math.max(0, Math.floor((Date.now() - ms) / 1000));
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.px(8)

        KeyedButton {
            key: Style.row_keys ? "T" : "D"
            label: "DND"
            active: NotificationState.dnd
            onActivated: {
                NotificationState.toggle_dnd();
                ThemeAudio.play("confirm");
            }
        }

        KeyedButton {
            key: "C"
            label: "Clear all"
            onActivated: root.popup.clear_and_close()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.px(8)

        Repeater {
            model: root.popup.tabs

            KeyedButton {
                id: tab_button
                required property string modelData
                required property int index
                key: String(tab_button.index + 1)
                label: tab_button.modelData
                active: root.popup.current_tab === tab_button.index
                onActivated: {
                    root.popup.set_tab(tab_button.index);
                    ThemeAudio.play("cursor");
                }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.px(320)

        ColumnLayout {
            anchors.centerIn: parent
            visible: root.popup.reticle_rows.length === 0
            spacing: Style.px(8)

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: Style.px(52)
                implicitHeight: Style.px(52)
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(Style.text_fg, 0.4)

                Text {
                    anchors.centerIn: parent
                    text: NotificationState.dnd ? "\u{f009b}" : "\u{f009a}"
                    color: Style.text_muted
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(6)
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.popup.current_tab === 2 ? "Nothing critical" : "All caught up"
                color: Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(0)
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.popup.counts_text
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
                font.letterSpacing: 2
            }
        }

        ListView {
            id: row_list
            anchors.fill: parent
            enabled: !root.popup.clearing
            visible: root.popup.reticle_rows.length > 0
            clip: true
            // An index model reads the live rows; an array model would snapshot copies of them.
            model: root.popup.reticle_rows.length

            delegate: Item {
                id: row_item
                required property int index
                readonly property var row: root.popup.reticle_rows[row_item.index] || ({ type: "" })
                readonly property bool selected: root.popup.reticle_cursor === row_item.index
                readonly property var entry: row_item.row.type === "entry" ? row_item.row.entry : null
                readonly property var note_actions: row_item.entry ? root.popup.actions_of(row_item.entry) : []

                width: ListView.view.width
                height: row_item.row.type === "app" ? app_row.implicitHeight : row_item.row.type === "entry" ? note.implicitHeight : 0

                Reticle.AppGroupRow {
                    id: app_row
                    visible: row_item.row.type === "app"
                    width: parent.width
                    icon: row_item.row.type === "app" ? row_item.row.icon : ""
                    name: row_item.row.type === "app" ? row_item.row.name : ""
                    count: row_item.row.type === "app" ? row_item.row.count : 0
                    unread: row_item.row.type === "app" ? row_item.row.unread : 0
                    critical: row_item.row.type === "app" && row_item.row.critical
                    expanded: row_item.row.type === "app" && row_item.row.expanded
                    selected: row_item.selected
                    onClicked: root.popup.reticle_click(row_item.index)
                }

                Reticle.ReticleNote {
                    id: note
                    visible: row_item.row.type === "entry"
                    width: parent.width
                    summary: row_item.entry && row_item.entry.notification ? row_item.entry.notification.summary : ""
                    body: row_item.entry && row_item.entry.notification ? NotificationState.clean_body(row_item.entry.notification.body) : ""
                    meta: row_item.entry ? (root.popup.current_tab === 1 ? "" : (row_item.entry.notification ? row_item.entry.notification.appName + " · " : "")) + root.age(row_item.entry.time) : ""
                    unread: !!row_item.entry && root.popup.is_unread(row_item.entry)
                    critical: !!row_item.entry && root.popup.is_critical(row_item.entry)
                    selected: row_item.selected
                    actions: row_item.note_actions
                    focused_action: row_item.selected ? root.popup.action_index : -1
                    onClicked: root.popup.reticle_click(row_item.index)
                    onAction: index => root.popup.reticle_invoke_action(row_item.entry, row_item.note_actions[index])
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true

        KeyedButton {
            key: "[ ]"
            label: root.popup.sub_views[root.popup.current_sub] || ""
            visible: root.popup.sub_views.length > 0
            onActivated: {
                root.popup.step_sub(1);
                ThemeAudio.play("cursor");
            }
        }

        Item { Layout.fillWidth: true }
    }
}
