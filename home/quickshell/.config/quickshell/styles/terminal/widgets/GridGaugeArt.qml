import QtQuick
import qs.theme

// Terminal's grid_gauge art: a row of block characters, "█" lit and "░" unlit, one per character cell like the hum and rain bars of the wttr header.
// The wide Volume app and countdown bars close the row in "[" and "]". A sibling file that only sets that would not load through the style art loader, so the kind decides here.
Item {
    id: root

    property var gauge: null
    readonly property bool bracketed: root.gauge && (root.gauge.kind === "app" || root.gauge.kind === "countdown")

    readonly property real level: root.gauge ? Math.max(0, Math.min(1, root.gauge.value)) : 0
    readonly property bool own_accent: root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light)
    readonly property color lit: root.gauge && root.gauge.hot ? Style.meter_hot : root.own_accent ? root.gauge.accent : Style.meter_on
    readonly property real edge: root.bracketed ? cell.advanceWidth : 0
    readonly property int cells: Math.max(1, Math.floor((root.width - 2 * root.edge) / cell.advanceWidth))
    readonly property int filled: Math.round(root.cells * root.level)

    // A line of block glyphs is taller than the gauge's slot, so it is centered and clipped to the middle of the cell.
    clip: true

    TextMetrics {
        id: cell

        font: lit_text.font
        text: "█"
    }

    Text {
        visible: root.bracketed
        height: root.height
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        font: lit_text.font
        text: "["
        color: Style.text_muted
    }

    Text {
        id: lit_text

        x: root.edge
        height: root.height
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        font.family: Style.font_family
        font.pixelSize: Style.fs(-1)
        text: "█".repeat(root.filled)
        color: root.lit
    }

    Text {
        x: root.edge + lit_text.width
        height: root.height
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        font: lit_text.font
        text: "░".repeat(Math.max(0, root.cells - root.filled))
        color: Style.meter_off
    }

    Text {
        visible: root.bracketed
        x: root.edge + root.cells * cell.advanceWidth
        height: root.height
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        font: lit_text.font
        text: "]"
        color: Style.text_muted
    }
}
