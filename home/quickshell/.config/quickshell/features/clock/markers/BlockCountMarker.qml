import QtQuick
import qs.theme
import qs.styles.reticle.widgets

// Reticle: the minutes to the meeting ("12m", "MTG" in a meeting) beside a 5-block gauge, one block per 3 minutes of the lead-in.
MarkerBase {
    id: root

    implicitWidth: layout.implicitWidth
    implicitHeight: layout.implicitHeight

    readonly property color tone: root.on_accent ? root.ink : Style.text_accent
    readonly property int block_size: Math.round(Style.px(8))

    // Sized from the widest label, so neither the minutes nor MTG resize the clock.
    TextMetrics {
        id: upcoming_width
        font: root.text_font
        text: "00m"
    }

    TextMetrics {
        id: mtg_width
        font: root.text_font
        text: "MTG"
    }

    Row {
        id: layout
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.ceil(Math.max(upcoming_width.advanceWidth, mtg_width.advanceWidth))
            text: root.in_meeting ? "MTG" : root.minutes + "m"
            textFormat: Text.PlainText
            color: root.tone
            font: root.text_font
            style: Style.bar_text_style
            styleColor: Style.bar_glow_color
        }

        Gauge {
            anchors.verticalCenter: parent.verticalCenter
            mode: "blocks"
            blocks: 5
            height: root.block_size
            width: root.block_size * 5 + gap * 4
            value: root.in_meeting ? 1 : root.progress
            mark_last: root.in_meeting || root.progress > 0.9
            accent: root.tone
            ink: root.on_accent ? root.ink : Theme.fg_strong
        }
    }
}
