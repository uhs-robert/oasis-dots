pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme

// Half-Life's reading_art: a ReadingTile as a HUD readout (icon, large numeral with a raised unit, slanted meter,
// label). Only a selectable tile keeps its box, which ReadingTile draws behind this.
Item {
    id: root

    property var reading: null

    readonly property bool boxed: !!root.reading && root.reading.selectable
    readonly property color tone: !root.reading ? Style.text_fg : root.reading.silenced ? Qt.alpha(Style.text_fg, 0.45) : root.reading.hot ? root.reading.alert : root.reading.warn ? Style.pal.warning : Style.text_fg
    readonly property int number_px: root.reading ? Math.round(Style.px(root.reading.number_size)) : 0
    readonly property bool inline_gauge: !!root.reading && root.reading.inline_gauge
    readonly property real side_pad: root.boxed ? Math.round(Style.px(11)) : Math.round(Style.px(4))
    readonly property real top_pad: Math.round(Style.px(root.boxed ? 9 : 4))
    readonly property real bottom_pad: Math.round(Style.px(root.boxed ? 8 : 2))

    implicitHeight: content.implicitHeight + root.top_pad + root.bottom_pad

    // Sits in the middle of the view's gap to the neighbor on the left.
    Rectangle {
        visible: !!root.reading && root.reading.divided
        x: -Math.round(Style.px(4))
        width: 1
        height: root.height
        color: Style.hairline
    }

    component Numeral: RowLayout {
        spacing: Math.round(Style.px(9))

        // The bar's icon, built by the view (styles cannot import features), in this readout's tone.
        Loader {
            id: icon
            visible: active
            active: !!root.reading && !!root.reading.icon_art
            sourceComponent: active ? root.reading.icon_art : null
            onLoaded: {
                item.tint = Qt.binding(() => Qt.alpha(root.tone, root.tone.a * 0.6));
                item.highlight = Qt.binding(() => root.tone);
            }
        }

        Row {
            spacing: Math.round(Style.px(2))

            Text {
                id: number
                height: Math.round(root.number_px * 0.95)
                verticalAlignment: Text.AlignVCenter
                text: root.reading ? root.reading.value : ""
                textFormat: Text.PlainText
                color: root.tone
                font.family: Style.number_font
                font.weight: Font.Bold
                font.pixelSize: Math.max(1, root.number_px)
            }

            Text {
                text: root.reading ? root.reading.unit : ""
                textFormat: Text.PlainText
                color: Style.text_muted
                font.family: Style.number_font
                font.weight: Font.Bold
                font.pixelSize: Math.max(1, Math.round(root.number_px * 0.35))
            }
        }

        Rectangle {
            visible: !!root.reading && root.reading.silenced
            Layout.leftMargin: Math.round(Style.px(4))
            implicitWidth: tag.implicitWidth + Math.round(Style.px(11))
            implicitHeight: tag.implicitHeight + 2
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(Style.pal.error, 0.5)

            Text {
                id: tag
                anchors.centerIn: parent
                text: Style.grid_cased("Muted")
                color: Style.pal.error
                font.family: Style.grid_label_font
                font.pixelSize: Style.fs(-5)
                font.bold: true
                font.letterSpacing: 2
            }
        }
    }

    component Caption: Text {
        text: root.reading ? Style.grid_cased(root.reading.label) : ""
        textFormat: Text.PlainText
        color: Style.text_muted
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-4)
        font.bold: true
        font.letterSpacing: Style.caps_tracking
    }

    component Meter: SkewBar {
        visible: !!root.reading && root.reading.gauge >= 0
        cells: root.reading ? root.reading.blocks : 10
        value: !root.reading || root.reading.silenced ? 0 : Math.max(0, root.reading.gauge)
        on_color: root.tone
    }

    ColumnLayout {
        id: content
        x: root.side_pad
        y: root.top_pad
        width: root.width - root.side_pad * 2
        spacing: Math.round(Style.px(5))

        RowLayout {
            Layout.fillWidth: true
            visible: root.inline_gauge
            spacing: Math.round(Style.px(18))

            ColumnLayout {
                spacing: Math.round(Style.px(4))
                Numeral {}
                Caption {}
            }

            Meter {
                Layout.fillWidth: true
                Layout.rightMargin: Math.round(Style.px(6))
                Layout.preferredHeight: Math.round(Style.px(13))
            }
        }

        Numeral {
            visible: !root.inline_gauge
        }

        Meter {
            visible: !root.inline_gauge && !!root.reading && root.reading.gauge >= 0
            Layout.fillWidth: true
            Layout.leftMargin: Math.round(Style.px(5))
            Layout.rightMargin: Math.round(Style.px(5))
            Layout.preferredHeight: Math.round(Style.px(11))
        }

        Text {
            Layout.fillWidth: true
            visible: !root.inline_gauge && text !== ""
            elide: Text.ElideRight
            text: root.reading ? Style.grid_cased(root.reading.detail) : ""
            textFormat: Text.PlainText
            color: root.tone
            font.family: Style.grid_label_font
            font.pixelSize: Style.fs(-3)
            font.bold: true
            font.letterSpacing: 1
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: Math.round(Style.px(5))
            visible: !root.inline_gauge

            Caption {}

            Item { Layout.fillWidth: true }

            Text {
                visible: text !== ""
                text: root.reading ? root.reading.side : ""
                textFormat: Text.PlainText
                color: Style.text_muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-3)
            }
        }
    }
}
