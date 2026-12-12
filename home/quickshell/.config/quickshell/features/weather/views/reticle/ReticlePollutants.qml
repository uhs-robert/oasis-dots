import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.reticle.widgets
import "ReticleDetail.js" as Detail

// Three pollutant cards in a row (PM2.5, PM10, ozone): the label, the reading in big digits, the unit, a 10-block bar
// filled to the reading's share of its WHO guideline value and a band tag. `reading` is { pm25, pm10, ozone } for
// one hour; a missing number shows a dash and an empty bar.
RowLayout {
    id: root

    property var reading: null

    readonly property var specs: [
        { key: "pm25", label: "PM2.5", guideline: Detail.who.pm25 },
        { key: "pm10", label: "PM10", guideline: Detail.who.pm10 },
        { key: "ozone", label: "OZONE", guideline: Detail.who.ozone }
    ]

    function band_color(band) {
        if (band === "good") return Style.pal.ok;
        if (band === "moderate") return Style.pal.warning;
        if (band === "high") return Style.pal.error;
        return Style.text_dim;
    }

    spacing: 8

    Repeater {
        model: root.specs

        Rectangle {
            id: card
            required property var modelData

            readonly property var value: root.reading ? root.reading[card.modelData.key] : null
            readonly property var share: Detail.share_of(card.value, card.modelData.guideline)
            readonly property string band: Detail.band_of(card.share)
            readonly property color tone: root.band_color(card.band)

            Layout.fillWidth: true
            Layout.preferredWidth: 0
            implicitHeight: card_column.implicitHeight + 14
            color: "transparent"
            border.width: 1
            border.color: Style.frame_border_color

            ColumnLayout {
                id: card_column
                anchors.fill: parent
                anchors.margins: 7
                spacing: 2

                Text {
                    text: card.modelData.label
                    color: Style.text_muted
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-5)
                    font.letterSpacing: Style.label_spacing
                }

                Text {
                    text: card.value === null || card.value === undefined ? "--" : card.value.toFixed(1)
                    color: Style.text_primary
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(8)
                    font.letterSpacing: 2
                }

                Text {
                    text: "µg/m³"
                    color: Style.text_dim
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-6)
                }

                Gauge {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    mode: "blocks"
                    blocks: Detail.pollutant_blocks
                    value: Detail.pollutant_lit(card.share) / Detail.pollutant_blocks
                    accent: card.tone
                    ink: Style.text_fg
                }

                Rectangle {
                    Layout.topMargin: 2
                    implicitWidth: band_text.implicitWidth + 12
                    implicitHeight: band_text.implicitHeight + 6
                    color: Qt.alpha(card.tone, 0.12)
                    border.width: 1
                    border.color: card.tone

                    Text {
                        id: band_text
                        anchors.centerIn: parent
                        text: Detail.band_labels[card.band]
                        color: card.tone
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: Style.label_spacing
                    }
                }
            }
        }
    }
}
