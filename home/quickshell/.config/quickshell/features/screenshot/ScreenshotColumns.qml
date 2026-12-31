pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.grid
import qs.ui.keys
import qs.ui.menu

// The screenshot menu in every style: one boxed column per section of the menu rows. The popup is hands-off and the
// Screenshot submap presses the keys, so the rows only show them.
RowLayout {
    id: root

    property var rows: []
    property var st: Style
    // Reticle's tighter rows, with its own heading type and key boxes in place of the style's section and menu row.
    property bool compact: false
    readonly property var sections: [...new Set(root.rows.map(r => r.section))]

    spacing: Math.round(Style.px(8))
    uniformCellSizes: true

    Repeater {
        model: root.sections

        GridTile {
            id: column
            required property string modelData
            readonly property int pad: root.compact ? Math.round(Style.px(10)) : Math.round(Style.px(8)) + Style.inset_pad
            readonly property var section_rows: root.rows.filter(r => r.section === column.modelData)

            plain: root.compact
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: list.implicitWidth + column.pad * 2
            implicitHeight: list.implicitHeight + column.pad * 2

            ColumnLayout {
                id: list
                anchors.fill: parent
                anchors.margins: column.pad
                spacing: root.compact ? Math.round(Style.px(6)) : 4

                Text {
                    visible: root.compact
                    text: column.modelData.toUpperCase()
                    color: Style.text_muted
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-5)
                    font.letterSpacing: 2
                }

                MenuSection {
                    visible: !root.compact
                    Layout.fillWidth: true
                    // A ruled heading is far wider than the rows and would set the column's width.
                    Layout.preferredWidth: 0
                    label: column.modelData
                }

                Repeater {
                    model: root.compact ? column.section_rows : []

                    CompactRow {}
                }

                Repeater {
                    model: root.compact ? [] : column.section_rows

                    StyledRow {}
                }
            }
        }
    }

    function glyph_color(section) {
        return section === "Record" ? Style.pal.warning : section === "Tools" ? Style.pal.secondary : Style.pal.primary;
    }

    component CompactRow: RowLayout {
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
            text: entry.modelData.short_label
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

    component StyledRow: MenuRow {
        id: row
        required property var modelData

        // Modern hides row keys in its lists; this menu is a key card, so it draws them itself.
        readonly property bool own_badge: !row.st.row_keys && !row.st.row_gutter

        Layout.fillWidth: true
        Layout.preferredHeight: Style.px(28)
        // The spare room keeps a label clear of its key badge; the row layout's own gap alone reads as touching.
        implicitWidth: content.implicitWidth + content.anchors.leftMargin + content.anchors.rightMargin + Style.px(20)
        base_radius: 6
        key: row.modelData.key

        RowLayout {
            id: content
            anchors.left: parent.left
            anchors.leftMargin: 6 + row.inset
            anchors.right: parent.right
            anchors.rightMargin: 6 + row.key_space
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Text {
                text: row.modelData.glyph
                color: row.fg(root.glyph_color(row.modelData.section))
                font.family: row.st.font_family
                font.pixelSize: row.st.font_size
            }

            RowLabel {
                Layout.fillWidth: true
                label: row.modelData.short_label
                color: row.fg(row.st.text_fg)
                font.family: row.st.font_family
                font.pixelSize: row.st.font_size
            }

            KeyBadge {
                visible: row.own_badge
                key: row.modelData.key
            }
        }
    }
}
