import QtQuick
import QtQuick.Layouts
import qs.features.popups.frames
import qs.theme
import qs.styles.peak.widgets as Peak
import qs.features.power
import qs.features.voice

// The confirm card: Confirm's question with Yes and No, dropped from the center island like the Power confirm.
Popup {
    id: root

    popup_name: "confirm"
    title: "Confirm"
    // Sized to the question on one line beside Yes and No, wrapping past the cap.
    title_value: root.peak_layout ? "CONFIRM" : ""
    title_status: root.peak_layout || root.st.title_status
    footer_override: root.peak_layout ? "y/Enter yes · n/Esc no" : ""
    preferred_width: root.peak_layout ? 420 : Math.min(440, Math.max(root.watch ? 260 : 200, question_metrics.width / Style.scale + (root.watch ? 24 : 110)))
    footer_hint: "y/Enter yes · n/Esc no"
    body_height: content.implicitHeight + 24
    // Exclusive for as long as the card asks: a grab that let go once the card was active handed the keyboard back to
    // the picker still closing behind it, and Hyprland passed it on to a window when that picker unmapped.
    hold_keyboard: true

    readonly property bool peak_layout: Style.popup_layout === "peak"
    readonly property bool watch: root.st.confirm_layout === "watch"

    TextMetrics {
        id: question_metrics
        text: root.watch ? Confirm.question.toUpperCase() : Confirm.question
        font.family: root.watch ? root.st.title_font_family : root.st.font_family
        font.pixelSize: root.watch ? root.st.fs(-5) : root.st.font_size
    }

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: column.implicitHeight
        focus: true

        Keys.onPressed: event => confirm_row.handle_key(event)

        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 8

            Peak.TickRuler {
                visible: root.peak_layout
                Layout.fillWidth: true
            }

            PowerConfirm {
                id: confirm_row
                Layout.fillWidth: true
                st: root.st
                question: Confirm.question
                onConfirmed: Confirm.answer(true, true)
                onCancelled: Confirm.answer(false, true)
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                visible: Confirm.listening
                text: VoxtypeState.recording ? "󰍬 Listening" : "󰔟 Transcribing"
                color: VoxtypeState.recording ? Style.pal.label : Style.pal.warning
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }
        }
    }
}
