pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import qs.features.keeptabs
import qs.features.clock
import qs.ui.gauges
import "KeeptabsFormat.js" as Fmt

// The Job console Usage tab: one row per limit, a red bar marking one at 85% or more. Contract as in UsageView.qml.
Item {
    id: root

    property var st: Style
    property bool draws_footer: false

    // ConsoleAgents' height, so switching tabs never resizes the popup.
    readonly property int wanted_height: Style.px(480)
    readonly property string title_value: root.rows.length === 0 ? "" : ClaudeUsageState.loading ? "LOADING" : "UPDATED " + TimeFormat.format(new Date(ClaudeUsageState.updated)).toUpperCase()
    readonly property color title_value_color: root.st.section_fg

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property var rows: ClaudeUsageState.rows

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.px(24)

            MenuSection {
                anchors.verticalCenter: parent.verticalCenter
                label: root.rows.length > 0 ? "CLAUDE LIMITS · " + root.rows.length : "CLAUDE LIMITS"
            }
        }

        Text {
            Layout.fillWidth: true
            visible: text !== ""
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: ClaudeUsageState.loading ? (root.rows.length === 0 ? "LOADING" : "") : ClaudeUsageState.error ? ClaudeUsageState.error : root.rows.length === 0 ? "NO USAGE DATA YET" : ""
            color: ClaudeUsageState.error && !ClaudeUsageState.loading ? Style.pal.error : root.st.text_muted
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-2)
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: root.rows

            delegate: Item {
                id: limit
                required property var modelData
                readonly property var projection: ClaudeUsageState.projection_of(limit.modelData)
                readonly property color level: Fmt.context_bar_color(limit.modelData.percent, root.colors)

                width: ListView.view.width
                height: limit_column.implicitHeight + 6

                Rectangle {
                    visible: limit.modelData.percent >= 85
                    width: 3
                    height: parent.height
                    color: Style.pal.error
                }

                ColumnLayout {
                    id: limit_column
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: limit.modelData.label
                            color: root.st.text_fg
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }

                        Text {
                            text: limit.modelData.percent + "%"
                            color: limit.level
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-1)
                        }
                    }

                    Meter {
                        Layout.fillWidth: true
                        implicitHeight: Style.px(11)
                        segment_count: 20
                        value: limit.modelData.percent / 100
                        on_color: limit.level
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            elide: Text.ElideRight
                            text: limit.modelData.resets !== "" ? "resets " + limit.modelData.resets : ""
                            color: root.st.text_dim
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }

                        Text {
                            visible: limit.projection.shown
                            text: limit.projection.short
                            color: !limit.projection.over ? root.st.text_dim : limit.modelData.percent >= 85 ? Style.pal.error : Style.pal.warning
                            font.family: root.st.font_family
                            font.pixelSize: root.st.fs(-3)
                        }
                    }
                }
            }
        }
    }
}
