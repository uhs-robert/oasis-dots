pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.popups.frames

// Reticle's screenshot view: the menu rows as three bordered columns, Capture, Record and Tools, each row a glyph, a
// label and its key box. The popup is hands-off and the Screenshot submap presses the keys, so the rows only show them.
ReticleSystemBody {
    id: root

    property var rows: []
    readonly property var sections: ["Capture", "Record", "Tools"]
    // Columns this narrow cannot hold the full labels, and the section already says "Record".
    readonly property var short_labels: ({ f: "Focused", R: "Region", W: "Window", S: "Screen", F: "Focused", p: "Pixel", t: "Text", x: "Scroll", X: "Stitch" })

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Repeater {
            model: root.sections

            Item {
                id: column
                required property string modelData

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                implicitHeight: list.implicitHeight + Math.round(Style.px(20))

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha(Style.text_fg, 0.4)
                }

                ColumnLayout {
                    id: list
                    anchors.fill: parent
                    anchors.margins: Math.round(Style.px(10))
                    spacing: Math.round(Style.px(6))

                    Text {
                        text: column.modelData.toUpperCase()
                        color: Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: 2
                    }

                    Repeater {
                        model: root.rows.filter(r => r.section === column.modelData)

                        RowLayout {
                            id: entry
                            required property var modelData

                            Layout.fillWidth: true
                            spacing: Math.round(Style.px(6))

                            Text {
                                text: entry.modelData.glyph
                                color: Style.text_fg
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-1)
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                                text: root.short_labels[entry.modelData.key] || entry.modelData.label
                                color: Style.text_fg
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-2)
                            }

                            Rectangle {
                                implicitWidth: Math.round(Style.px(16))
                                implicitHeight: Math.round(Style.px(16))
                                color: "transparent"
                                border.width: 1
                                border.color: Qt.alpha(Style.text_accent, 0.7)

                                Text {
                                    anchors.centerIn: parent
                                    text: entry.modelData.key
                                    color: Style.text_accent
                                    font.family: Style.number_font
                                    font.pixelSize: Style.fs(-4)
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
