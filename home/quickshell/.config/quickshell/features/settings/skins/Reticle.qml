import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme

// Reticle: text-only section rows (the cursor mark, key cap and tinted outline come from the Reticle tokens through MenuRow)
// and bracket corners on the help card. See Default.qml for the slot contract.
QtObject {
    readonly property Component nav_item: Component {
        MenuRow {
            id: row
            property var ctx: ({ st: Style, section: { glyph: "", label: "" }, index: 0, selected: false, text_bump: 0 })
            readonly property real need: 16 + row.inset + row.key_space + layout.implicitWidth

            base_radius: 0
            selected: row.ctx.selected
            key: row.ctx.index < 9 ? String(row.ctx.index + 1) : ""

            RowLayout {
                id: layout
                anchors.left: parent.left
                anchors.leftMargin: 8 + row.inset
                anchors.right: parent.right
                anchors.rightMargin: 8 + row.key_space
                anchors.verticalCenter: parent.verticalCenter

                RowLabel {
                    Layout.fillWidth: true
                    label: row.ctx.section.label
                    color: row.fg(row.selected ? row.ctx.st.text_fg : row.ctx.st.text_muted)
                    font.family: row.ctx.st.font_family
                    font.pixelSize: row.ctx.st.font_size + row.ctx.text_bump
                }
            }
        }
    }

    // None: the board's faint grid is left out until the launcher's frame art can be shared.
    readonly property Component backdrop: Component {
        Item {
            property var ctx
        }
    }

    readonly property Component panel_art: Component {
        Item {
            id: art
            property var ctx

            Repeater {
                model: [[0, 0], [1, 0], [0, 1], [1, 1]]

                Item {
                    required property var modelData
                    readonly property real arm: Style.px(8)
                    x: modelData[0] === 0 ? -Style.px(6) : art.width - arm + Style.px(6)
                    y: modelData[1] === 0 ? -Style.px(6) : art.height - arm + Style.px(6)
                    width: arm
                    height: arm

                    Rectangle {
                        width: parent.width
                        height: 1
                        y: modelData[1] === 0 ? 0 : parent.height - 1
                        color: art.ctx.st.hairline
                    }

                    Rectangle {
                        width: 1
                        height: parent.height
                        x: modelData[0] === 0 ? 0 : parent.width - 1
                        color: art.ctx.st.hairline
                    }
                }
            }
        }
    }
}
