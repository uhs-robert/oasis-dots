import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import qs.features.popups
import qs.features.popups.frames
import qs.features.audio
import "MailParse.js" as Parse

Popup {
    id: root

    popup_name: "mail"
    preferred_width: root.reticle_layout ? 480 : 320
    title_value: root.reticle_layout ? MailState.total + " UNREAD" : ""
    title_status: root.reticle_layout || root.st.title_status
    footer_override: root.reticle_layout ? "j/k h/l move · i inbox · u next unread · r refresh · q close" : "i inbox · u unread · r refresh · ? help · q close"
    footer_hint: "j/k move · gg/G first/last · i inbox · u next unread · r refresh · q close"
    body_height: content.implicitHeight + 24
    jumps_enabled: true
    cursor_state: root.selected
    wheel_steps: true
    onWheel_stepped: (dir, horizontal) => {
        if (!horizontal) root.selected = root.clamp_index(root.selected, dir, 0, root.rows.length);
    }

    readonly property bool reticle_layout: Style.popup_layout === "reticle"

    // The most lines of folders drawn, so a mailbox with many unread folders or accounts cannot outgrow the popup.
    readonly property int max_rows: 12
    // Reticle's tiles carry their own account line, so only the list view regroups and counts account lines.
    readonly property var rows: root.reticle_layout ? MailState.counted_folders.slice(0, root.max_rows) : Parse.fit_lines(Parse.by_account(MailState.counted_folders), root.max_rows)
    readonly property int hidden_rows: MailState.counted_folders.length - root.rows.length

    property int selected: 0
    onRowsChanged: if (selected >= rows.length) selected = Math.max(0, rows.length - 1)

    // Room for the most messages any listed folder can show, so the popup keeps its height as the cursor moves.
    readonly property int preview_slots: root.rows.reduce((most, f) => Math.max(most, Math.min(f.unread, MailPreviewState.limit)), 0)

    readonly property bool is_open: Popups.open_name === "mail"
    // The folder the headers are for: the one under the cursor. Empty while headers are not allowed, so that they are
    // asked for again once a recording or share ends.
    readonly property string preview_id: MailPreviewState.allowed && root.is_open && root.rows.length > 0 ? root.rows[Math.min(root.selected, root.rows.length - 1)].id : ""
    onPreview_idChanged: MailPreviewState.show(root.preview_id)
    onIs_openChanged: if (is_open) {
        root.selected = 0;
        MailState.refresh();
    }
    search_enabled: true
    search_rows: root.rows.map(f => f.account + " " + f.path)
    search_cursor: root.selected
    onSearch_select: index => root.selected = index
    onJump_first: root.selected = 0
    onJump_last: root.selected = Math.max(0, root.rows.length - 1)

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: root.reticle_layout ? reticle_view.implicitHeight : main_column.implicitHeight
        focus: true

        Keys.onPressed: event => {
            const before = root.cursor_key();
            const dy = event.key === Qt.Key_J ? 1 : event.key === Qt.Key_K ? -1 : 0;
            const dx = root.reticle_layout ? (event.key === Qt.Key_L ? 1 : event.key === Qt.Key_H ? -1 : 0) : 0;
            if (dy !== 0 && root.reticle_layout) {
                root.selected = root.grid_index(root.selected, 0, dy, root.rows.length, 3, 0);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (dy !== 0) {
                root.selected = root.wrap_index(root.selected, dy, 0, root.rows.length);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (dx !== 0) {
                root.selected = root.grid_index(root.selected, dx, 0, root.rows.length, 3, 0);
                root.play_if_moved(before);
                event.accepted = true;
            } else if (event.key === Qt.Key_I) {
                ThemeAudio.play("confirm");
                Popups.close();
                MailActions.open_inbox();
                event.accepted = true;
            } else if (event.key === Qt.Key_U) {
                ThemeAudio.play("confirm");
                Popups.close();
                MailActions.next_unread();
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                ThemeAudio.play("confirm");
                MailState.refresh();
                event.accepted = true;
            }
        }

        ReticleMail {
            id: reticle_view
            visible: root.reticle_layout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            folders: root.rows
            selected: root.selected
            hidden: root.hidden_rows
            empty_text: MailState.refused ? MailState.message : "No unread mail"
            preview_on: MailSettings.mail_preview
            preview_allowed: MailPreviewState.allowed
            preview_slots: root.preview_slots
            messages: MailPreviewState.rows
            headers_failed: MailPreviewState.status === "failed"
            truncated: MailState.truncated
            onFolder_picked: index => root.selected = index
            onInbox: {
                ThemeAudio.play("confirm");
                Popups.close();
                MailActions.open_inbox();
            }
            onNext_unread: {
                ThemeAudio.play("confirm");
                Popups.close();
                MailActions.next_unread();
            }
        }

        ColumnLayout {
            id: main_column
            visible: !root.reticle_layout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 2

            // Folder names and message text start at the same x: the row's cursor room, then this slot for the unread dot.
            readonly property int mark_slot: Math.round(root.st.fs(-1) * 0.9)
            // A pixel font's smallest size cannot be read inside a box, so there the count is a bare numeral at row size.
            readonly property bool bare_counts: root.st.fs(-3) < 10

            Text {
                visible: root.rows.length === 0
                text: MailState.refused ? MailState.message : "No unread mail"
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                textFormat: Text.PlainText
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
                // A pixel font reports no leading, so wrapped lines would overlap.
                lineHeightMode: Text.FixedHeight
                lineHeight: font.pixelSize + 5
            }

            MailHeading {
                visible: root.rows.length > 0
                label: "Folders"
            }

            Repeater {
                model: root.rows

                ColumnLayout {
                    id: folder_item
                    required property var modelData
                    required property int index
                    readonly property bool starts_account: folder_item.index === 0 || root.rows[folder_item.index - 1].account !== folder_item.modelData.account

                    Layout.fillWidth: true
                    spacing: 2

                    RowLabel {
                        visible: folder_item.starts_account
                        Layout.fillWidth: true
                        Layout.topMargin: folder_item.index === 0 ? 0 : 6
                        Layout.preferredHeight: font.pixelSize + 6
                        verticalAlignment: Text.AlignVCenter
                        // StyledText, which marks a search match, can only elide at the end.
                        elide: marked === null ? Text.ElideMiddle : Text.ElideRight
                        maximumLineCount: 1
                        label: folder_item.modelData.account
                        color: root.st.text_dim
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-3)
                    }

                    MenuRow {
                        id: folder_row
                        Layout.fillWidth: true
                        height: Style.px(26)
                        selected: folder_item.index === root.selected

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6 + folder_row.inset + main_column.mark_slot
                            anchors.rightMargin: 6 + folder_row.key_space
                            spacing: 8

                            RowLabel {
                                Layout.fillWidth: true
                                // Middle, so a deep path keeps the folder's own name.
                                elide: marked === null ? Text.ElideMiddle : Text.ElideRight
                                maximumLineCount: 1
                                wrapMode: Text.NoWrap
                                label: folder_item.modelData.path
                                color: folder_row.fg(root.st.text_fg)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-1)
                            }

                            Rectangle {
                                implicitWidth: main_column.bare_counts ? count_text.implicitWidth : Math.max(implicitHeight, count_text.implicitWidth + 8)
                                implicitHeight: count_text.font.pixelSize + 6
                                radius: Style.radius(3)
                                color: "transparent"
                                border.width: main_column.bare_counts ? 0 : 1
                                border.color: folder_row.fg(Qt.alpha(Theme.yellow, 0.7))

                                Text {
                                    id: count_text
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: String(folder_item.modelData.unread)
                                    color: folder_row.fg(Theme.yellow)
                                    font.family: root.st.label_font_family
                                    font.pixelSize: main_column.bare_counts ? root.st.fs(-1) : root.st.fs(-3)
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.selected = folder_item.index
                        }
                    }
                }
            }

            Text {
                visible: root.hidden_rows > 0 || MailState.truncated
                text: root.hidden_rows > 0 ? "and " + root.hidden_rows + " more folders" : "The list was cut short"
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-3)
            }

            // Headers only while the setting is on and nobody can see the screen; `allowed` turns false the moment a recording or share starts.
            ColumnLayout {
                id: preview
                visible: MailSettings.mail_preview && root.rows.length > 0
                // Not `visible`, which would give up the height and shrink the popup under the cursor.
                opacity: MailPreviewState.allowed ? 1 : 0
                Layout.fillWidth: true
                Layout.topMargin: 8
                spacing: 4

                // Explicit line boxes: a pixel font with no leading reports a line height its glyphs overflow.
                readonly property int sender_px: root.st.fs(-2)
                readonly property int subject_px: root.st.fs(-3)
                readonly property int line_pad: 5
                readonly property int message_height: preview.sender_px + preview.subject_px + 2 * preview.line_pad
                readonly property int message_gap: 6

                MailHeading {
                    label: "Latest in " + (root.rows.length > 0 ? root.rows[Math.min(root.selected, root.rows.length - 1)].name : "")
                }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(messages.implicitHeight, root.preview_slots * (preview.message_height + preview.message_gap) - preview.message_gap)

                    ColumnLayout {
                        id: messages
                        width: parent.width
                        spacing: preview.message_gap

                        Text {
                            visible: MailPreviewState.status === "failed"
                            text: "Headers unavailable. Turn on header sharing in DesertBird."
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            color: root.st.text_dim
                            font.family: root.st.font_family
                            font.pixelSize: preview.subject_px
                            lineHeightMode: Text.FixedHeight
                            lineHeight: preview.subject_px + preview.line_pad
                        }

                        Repeater {
                            model: MailPreviewState.allowed ? MailPreviewState.rows : []

                            // A row that is never selected, for the same cursor room as the folder rows.
                            MenuRow {
                                id: message_row
                                required property var modelData
                                readonly property real text_x: 6 + message_row.inset + main_column.mark_slot
                                Layout.fillWidth: true
                                implicitHeight: preview.message_height

                                Rectangle {
                                    x: 6 + message_row.inset
                                    y: Math.round((preview.sender_px + preview.line_pad - height) / 2)
                                    width: Math.max(5, Math.round(preview.sender_px * 0.4))
                                    height: width
                                    radius: Style.radius(width / 2)
                                    color: Theme.yellow
                                }

                                Text {
                                    id: age_text
                                    anchors.right: parent.right
                                    anchors.rightMargin: 6
                                    height: preview.sender_px + preview.line_pad
                                    verticalAlignment: Text.AlignVCenter
                                    textFormat: Text.PlainText
                                    text: Parse.age(message_row.modelData.date, new Date())
                                    color: root.st.text_dim
                                    font.family: root.st.font_family
                                    font.pixelSize: preview.subject_px
                                }

                                Text {
                                    x: message_row.text_x
                                    width: age_text.x - 8 - x
                                    height: preview.sender_px + preview.line_pad
                                    verticalAlignment: Text.AlignVCenter
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    text: message_row.modelData.from
                                    color: root.st.text_fg
                                    font.family: root.st.font_family
                                    font.pixelSize: preview.sender_px
                                }

                                Text {
                                    x: message_row.text_x
                                    y: preview.sender_px + preview.line_pad
                                    width: parent.width - x - 6
                                    height: preview.subject_px + preview.line_pad
                                    verticalAlignment: Text.AlignVCenter
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    text: message_row.modelData.subject || "(no subject)"
                                    color: root.st.text_dim
                                    font.family: root.st.font_family
                                    font.pixelSize: preview.subject_px
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
