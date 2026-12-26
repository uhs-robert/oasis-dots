pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme
import qs.features.popups.frames
import qs.features.clock
import qs.styles.reticle.widgets as Reticle
import "MailParse.js" as Parse

// Reticle's mail view: one tile per unread folder in three columns, the Latest headers of the chosen folder, and the
// Inbox and Next unread buttons. A view over MailPopup's state: the popup keeps the keys and the cursor, a click on a
// tile calls `folder_picked`. The tiles wrap into rows of a third of the width each, so one folder does not stretch
// across the popup.
ReticleSystemBody {
    id: root

    property var folders: []
    property int selected: 0
    property bool preview_on: false
    property bool preview_allowed: false
    property int preview_slots: 0
    property var messages: []
    property string empty_text: ""
    property int hidden: 0
    property bool truncated: false
    property bool headers_failed: false
    readonly property int columns: 3

    signal folder_picked(int index)
    signal inbox()
    signal next_unread()

    Text {
        Layout.fillWidth: true
        visible: root.folders.length === 0
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: root.empty_text
        color: Style.text_dim
        font.family: Style.font_family
        font.pixelSize: Style.fs(-2)
    }

    GridLayout {
        id: tiles
        Layout.fillWidth: true
        columns: root.columns
        columnSpacing: Math.round(Style.px(8))
        rowSpacing: Math.round(Style.px(8))

        Repeater {
            model: root.folders

            Reticle.ReadingTile {
                id: tile
                required property var modelData
                required property int index

                Layout.preferredWidth: (root.width - (root.columns - 1) * tiles.columnSpacing) / root.columns
                clickable: true
                // The account is the sub line, for two inboxes that share a name.
                label: tile.modelData.path
                value: String(tile.modelData.unread)
                sub: tile.modelData.account
                selected: tile.index === root.selected
                onClicked: root.folder_picked(tile.index)
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: root.hidden > 0 || root.truncated
        text: root.hidden > 0 ? "and " + root.hidden + " more folders" : "The list was cut short"
        color: Style.text_dim
        font.family: Style.font_family
        font.pixelSize: Style.fs(-3)
    }

    // Headers show only while the setting is on and nobody can see the screen, as in the old view.
    Item {
        visible: root.preview_on && root.folders.length > 0
        // Not `visible`, which would give up the height and shrink the popup under the cursor.
        opacity: root.preview_allowed ? 1 : 0
        Layout.fillWidth: true
        // The blank probes stand in for messages that are not loaded, at the height of real ones.
        implicitHeight: Math.max(preview.implicitHeight, latest_label.implicitHeight + latest_label.Layout.topMargin + root.preview_slots * (probe.implicitHeight + preview.spacing))

        ColumnLayout {
            id: preview
            width: parent.width
            spacing: Math.round(Style.px(8))

            ReticleSectionLabel {
                id: latest_label
                // Stays up while headers are withheld, so its line is part of the reserved height.
                visible: !root.preview_allowed || root.messages.length > 0
                label: "Latest"
            }

            Text {
                Layout.fillWidth: true
                visible: root.preview_allowed && root.headers_failed
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: "Headers unavailable. Turn on header sharing in DesertBird."
                color: Style.text_dim
                font.family: Style.font_family
                font.pixelSize: Style.fs(-3)
            }

            Repeater {
                model: root.preview_allowed ? root.messages : []

                ColumnLayout {
                    id: message
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        text: message.modelData.subject || "(no subject)"
                        color: Style.text_fg
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-1)
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        text: message.modelData.from + " / " + Parse.short_date(message.modelData.date, new Date(), TimeFormat.format)
                        color: Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-3)
                    }
                }
            }
        }
    }

    Column {
        id: probe
        visible: false

        Text {
            text: " "
            font.family: Style.font_family
            font.pixelSize: Style.fs(-1)
        }

        Text {
            text: " "
            font.family: Style.number_font
            font.pixelSize: Style.fs(-3)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        KeyedButton {
            key: "i"
            label: "Inbox"
            onActivated: root.inbox()
        }

        KeyedButton {
            key: "u"
            label: "Next unread"
            active: true
            onActivated: root.next_unread()
        }

        Item { Layout.fillWidth: true }
    }
}
