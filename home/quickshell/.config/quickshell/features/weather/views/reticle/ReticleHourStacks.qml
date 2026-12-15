import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.reticle.widgets
import qs.features.weather.views.shared
import "ReticleStacks.js" as Stacks

// Block stacks in a row: the weather glyph on top, the value over the stack, the rain chance and the hour label
// below. `items` holds every hour; the window of `span` hours slides with `cursor`. HourlyTrack is not used because
// it fixes each hour at 56px, which fits only about seven hours in this popup.
// Each item: { code, is_day, frac (0-1), text, pop, label, color? }. `color_at` maps a block's place (0-1) to its
// color; an item with its own `color` paints the whole stack in it (an AQI band, which is one color per hour).
Item {
    id: root

    property var items: []
    property int cursor: 0
    property var color_at: f => Style.text_primary
    // Called with the clicked hour's index in `items`; the popup owns the cursor, so clicks report up.
    property var on_select: function (i) {}
    // Hours shown at once, and the Style.fs steps for the figure and for the rain chance and hour label. Fewer hours
    // give each slot room for the larger steps, so each view passes its own values.
    property int span: Stacks.window_span
    property int value_step: -5
    property int label_step: -6

    readonly property int first: Stacks.window_start(root.cursor, root.items.length, root.span)
    readonly property var shown: root.items.slice(root.first, root.first + root.span)
    readonly property real slot_w: root.width / root.span

    Repeater {
        model: root.shown

        Item {
            id: slot
            required property var modelData
            required property int index
            readonly property int item_index: root.first + slot.index
            readonly property bool selected: slot.item_index === root.cursor

            x: slot.index * root.slot_w
            width: root.slot_w
            height: root.height

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                color: slot.selected ? Style.selection_bg : "transparent"
                border.width: 1
                border.color: slot.selected ? Style.selection_border : Style.frame_border_color
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 2

                WeatherIcon {
                    Layout.alignment: Qt.AlignHCenter
                    size: Math.max(12, Math.min(24, root.slot_w - 10))
                    code: slot.modelData.code
                    is_day: slot.modelData.is_day
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: slot.modelData.text
                    color: slot.selected ? Style.text_primary : Style.text_fg
                    font.family: Style.font_family
                    // Four characters ("0.19", "100%") would touch the next stack at the full size.
                    font.pixelSize: slot.modelData.text.length > 3 ? Style.fs(root.value_step - 1) : Style.fs(root.value_step)
                }

                BlockStack {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillHeight: true
                    Layout.preferredWidth: Math.max(8, Math.min(14, root.slot_w - 14))
                    low: 0
                    high: slot.modelData.frac
                    zero_empty: true
                    selected: slot.selected
                    accent: Style.text_primary
                    ink: Style.text_fg
                    block_color: slot.modelData.color !== undefined ? (f => slot.modelData.color) : root.color_at
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    // A pop of -1 means no forecast hour matched (an air hour), so nothing is claimed.
                    text: slot.modelData.pop >= 0 ? slot.modelData.pop + "%" : ""
                    color: slot.modelData.pop > 0 ? Theme.info : Style.text_muted
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(root.label_step)
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: slot.modelData.label
                    color: slot.selected ? Style.text_primary : Style.text_muted
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(root.label_step)
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.on_select(slot.item_index)
            }
        }
    }
}
