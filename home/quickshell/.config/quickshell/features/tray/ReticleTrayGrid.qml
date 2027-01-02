pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.theme
import qs.ui.grid
import "ReticleTray.js" as Pt

// The tray grid: boxed icon cells in three columns (two where a cell cannot fit an app name, see `columns`), the way a
// phone dock reads, with the app name and its status under the icon. Each cell is a GridTile, so it takes the style's own frame look.
// A view over TrayPopup (`popup`, which names each app): `cells` is the tray items themselves, so a changing icon or
// tooltip updates its cell instead of rebuilding them all, and the popup keeps the cursor and the keys.
// Cells keep a third of the width, so one app does not stretch across the popup.
// A left click calls `activated`, a right click `menu_requested`, a middle click `secondary`.
GridLayout {
    id: root

    property var popup: null
    // The width to split in thirds: the caller's column, not this grid's own width, which follows its cells.
    property real full_width: 0
    property var cells: []
    property int selected: 0
    // The cursor shows only while the popup is on the grid, so an open menu is the one lit thing.
    property bool cursor_shown: true

    signal activated(int index)
    signal menu_requested(int index)
    signal secondary(int index)

    // A style's inner ring (NES, SNES, FF7) eats into a small cell on both sides.
    readonly property real ring: Style.frame_inset_width > 0 ? Style.inset_pad : 0
    readonly property real cell_margin: Math.round(Style.px(6)) + root.ring
    // A cell is wide enough when a ten-letter app name fits in the style's own font between its margins; a wide pixel
    // font (NES) needs more room than a narrow one, so the minimum follows the font and not a fixed width.
    columns: Pt.columns_for(root.full_width, root.columnSpacing, name_probe.advanceWidth + 2 * root.cell_margin)
    columnSpacing: Math.round(Style.px(8))
    rowSpacing: Math.round(Style.px(8))

    TextMetrics {
        id: name_probe
        text: "Betterbird"
        font.family: Style.font_family
        font.pixelSize: Style.fs(-2)
    }

    // The cell for an app, so the popup can scroll it into view.
    function cell_item(index) {
        return cells_repeater.itemAt(index);
    }

    Repeater {
        id: cells_repeater
        model: root.cells

        Item {
            id: cell
            required property var modelData
            required property int index

            readonly property bool picked: root.cursor_shown && cell.index === root.selected
            readonly property bool inverted: cell.picked && Style.selection_inverse

            // A cell fills its column but never more than one column's share, so one or two apps keep their size
            // instead of stretching across the popup.
            readonly property real share: Pt.cell_width(root.full_width, root.columnSpacing, root.columns)
            Layout.fillWidth: true
            Layout.preferredWidth: cell.share
            Layout.maximumWidth: cell.share
            implicitHeight: Math.round(Style.px(84))

            GridTile {
                id: box
                anchors.fill: parent
                picked: cell.picked
                hovered: area.containsMouse
                keep_square: false
                kind: "tray"
                index: cell.index
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.cell_margin
                spacing: Math.round(Style.px(3))

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.round(Style.px(28))
                    Layout.preferredHeight: Math.round(Style.px(28))

                    IconImage {
                        anchors.fill: parent
                        implicitSize: Math.round(Style.px(28))
                        source: cell.modelData.icon
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.popup.app_name(cell.modelData)
                    color: cell.inverted ? Style.selection_fg : Style.text_fg
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-2)
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: root.popup.detail(cell.modelData)
                    color: cell.inverted ? Style.selection_fg : box.muted_ink
                    font.family: Style.number_font
                    font.pixelSize: Style.fs(-4)
                }
            }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) root.menu_requested(cell.index);
                    else if (mouse.button === Qt.MiddleButton) root.secondary(cell.index);
                    else root.activated(cell.index);
                }
            }
        }
    }
}
