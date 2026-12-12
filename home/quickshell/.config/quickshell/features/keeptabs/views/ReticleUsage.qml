import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.keeptabs
import qs.features.clock
import qs.styles.reticle.widgets as Reticle
import "KeeptabsFormat.js" as Fmt

// The Reticle Usage tab: one memory-card block per limit, the percent in large digits over a 20-block gauge.
// A card at 85% or more takes an error outline. Contract as in UsageView.qml.
Item {
    id: root

    property var st: Style
    property bool draws_footer: false

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property var rows: ClaudeUsageState.rows

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: ClaudeUsageState.loading ? "Loading…" : ClaudeUsageState.error ? ClaudeUsageState.error : (ClaudeUsageState.updated > 0 ? "Claude usage / updated " + TimeFormat.format(new Date(ClaudeUsageState.updated)) : "Claude usage")
            color: ClaudeUsageState.error && !ClaudeUsageState.loading ? Style.pal.warning : root.st.text_muted
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-4)
            font.bold: true
            font.letterSpacing: 2.5
            font.capitalization: Font.AllUppercase
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 24
            visible: root.rows.length === 0 && !ClaudeUsageState.loading && !ClaudeUsageState.error
            text: "No usage data yet"
            color: root.st.text_dim
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-2)
            font.letterSpacing: 2
            font.capitalization: Font.AllUppercase
        }

        Repeater {
            model: root.rows

            Rectangle {
                id: card
                required property var modelData
                readonly property var projection: ClaudeUsageState.projection_of(card.modelData)
                readonly property bool hot: card.modelData.percent >= 85
                readonly property color level: Fmt.context_bar_color(card.modelData.percent, root.colors)

                Layout.fillWidth: true
                Layout.preferredHeight: card_column.implicitHeight + 16
                color: card.hot ? Qt.alpha(Style.pal.error, 0.06) : "transparent"
                border.width: 1
                border.color: card.hot ? Style.pal.error : Qt.alpha(root.st.text_strong, 0.22)

                ColumnLayout {
                    id: card_column
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: card.modelData.label
                            color: root.st.text_fg
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }

                        Text {
                            text: card.modelData.percent + "%"
                            color: card.level
                            font.family: root.st.number_font
                            font.pixelSize: root.st.fs(3)
                        }
                    }

                    Reticle.Gauge {
                        Layout.fillWidth: true
                        mode: "blocks"
                        blocks: 20
                        accent: card.level
                        ink: root.st.text_strong
                        value: card.modelData.percent / 100
                        implicitHeight: Style.px(11)
                    }

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            visible: card.modelData.resets !== ""
                            text: "resets " + card.modelData.resets
                            color: root.st.text_dim
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                        }

                        Text {
                            visible: card.projection.shown
                            text: card.projection.short
                            color: card.projection.over ? Style.pal.warning : root.st.text_dim
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-4)
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
