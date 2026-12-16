pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme
import qs.features.popups.frames
import qs.features.bar
import qs.ui.grid

// Reticle's Start view: Apps and Settings as wide launch rows (glyph box, label, hint, key box), a SESSION label, then
// one row of four tall buttons for the Power actions, Power Off with a red edge. A view over StartPopup's state: the
// popup keeps the keys and the cursor (`selected` counts the two launch rows first), and a click calls `picked`.
// Under grid_icons the glyphs come from the style's icon set, as icon "start" with the variants in `icon_variants`.
ReticleSystemBody {
    id: root

    property var labels: []
    property var keys: []
    property var glyphs: []
    property int selected: 0
    readonly property var hints: ["Search and launch", ""]
    readonly property var icon_variants: ["apps", "settings", "lock", "logout", "reboot", "poweroff"]

    signal picked(int index)

    Repeater {
        model: 2

        Item {
            id: launch
            required property int index

            readonly property bool chosen: launch.index === root.selected
            readonly property bool inverted: launch.chosen && Style.selection_inverse
            // Apps is the main action, so its row is the bigger one (start-C: 72 and 62 px rows, 44 and 36 px glyph boxes).
            readonly property bool main_row: launch.index === 0

            Layout.fillWidth: true
            implicitHeight: Math.round(Style.px(launch.main_row ? 72 : 62))

            GridTile {
                id: tile
                anchors.fill: parent
                picked: launch.chosen
                hovered: area.containsMouse
                kind: "launch"
                index: launch.index
                key: root.keys[launch.index] || ""
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Math.round(Style.px(10)) + tile.ring + tile.cursor_room
                anchors.rightMargin: Math.round(Style.px(10)) + tile.ring
                spacing: Math.round(Style.px(12))

                GridTile {
                    Layout.preferredWidth: Math.round(Style.px(launch.main_row ? 44 : 36))
                    Layout.preferredHeight: Math.round(Style.px(launch.main_row ? 44 : 36))
                    small: true
                    line_color: launch.inverted ? Style.selection_fg : Qt.alpha(Style.text_fg, 0.4)

                    Text {
                        anchors.centerIn: parent
                        visible: !Style.grid_icons
                        text: root.glyphs[launch.index] || ""
                        color: launch.inverted ? Style.selection_fg : Style.text_fg
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(5)
                    }

                    BarIcon {
                        anchors.centerIn: parent
                        visible: Style.grid_icons
                        name: "start"
                        variant: root.icon_variants[launch.index]
                        glyph: root.glyphs[launch.index] || ""
                        tint: launch.inverted ? Style.selection_fg : Style.text_fg
                        font_family: Style.font_family
                        glyph_size: Style.fs(5)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(Style.px(2))

                    Text {
                        // fillWidth with a left alignment: a lone label (Settings, no hint) otherwise centres in the column.
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: Style.grid_all_cased(root.labels[launch.index] || "")
                        color: launch.inverted ? Style.selection_fg : Style.text_fg
                        font.family: Style.title_font_family
                        font.pixelSize: Style.fs(launch.main_row ? 2 : 1)
                    }

                    Text {
                        Layout.alignment: Qt.AlignLeft
                        visible: root.hints[launch.index] !== ""
                        text: Style.grid_sub_cased(root.hints[launch.index] || "")
                        color: launch.inverted ? Style.selection_fg : Style.text_muted
                        font.family: Style.grid_label_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: Style.grid_sub_tracking / 2
                    }
                }

                GridTile {
                    visible: !tile.label_in_border
                    Layout.preferredWidth: Math.round(Style.px(16))
                    Layout.preferredHeight: Math.round(Style.px(16))
                    small: true
                    line_color: launch.inverted ? Style.selection_fg : Qt.alpha(Style.text_fg, 0.4)

                    Text {
                        anchors.centerIn: parent
                        text: root.keys[launch.index] || ""
                        color: launch.inverted ? Style.selection_fg : Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-4)
                    }
                }
            }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.picked(launch.index)
            }
        }
    }

    ReticleSectionLabel {
        in_grid: true
        label: "Session"
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Repeater {
            model: Math.max(0, root.labels.length - 2)

            KeyedButton {
                id: session
                in_grid: true
                required property int index

                readonly property int slot: session.index + 2

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                tall: true
                key: root.keys[session.slot] || ""
                glyph: root.glyphs[session.slot] || ""
                glyph_art: Style.grid_icons ? session_icon : null
                label: root.labels[session.slot] || ""
                focused: session.slot === root.selected
                // Power Off is the last action, the one that ends the session.
                edge: session.slot === root.labels.length - 1 ? Style.pal.error : "transparent"
                onActivated: root.picked(session.slot)

                Component {
                    id: session_icon

                    BarIcon {
                        name: "start"
                        variant: root.icon_variants[session.slot] || ""
                        glyph: session.glyph
                        tint: session.tall_ink
                        font_family: Style.font_family
                        glyph_size: Style.fs(5)
                    }
                }
            }
        }
    }
}
