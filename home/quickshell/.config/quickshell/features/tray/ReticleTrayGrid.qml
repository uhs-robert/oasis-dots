pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.theme
import "ReticleTray.js" as Pt

// Reticle's tray grid: boxed icon cells in three columns, the way a phone dock reads, with the app name and its status
// under the icon. A view over TrayPopup (`popup`, which names each app): `cells` is the tray items themselves, so a
// changing icon or tooltip updates its cell instead of rebuilding them all, and the popup keeps the cursor and the
// keys. Cells keep a third of the width, so one app does not stretch across the popup. A left click calls `activated`, a right click `menu_requested`, a middle click `secondary`.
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

    columns: Pt.columns
    columnSpacing: Math.round(Style.px(8))
    rowSpacing: Math.round(Style.px(8))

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

            Layout.preferredWidth: (root.full_width - (Pt.columns - 1) * root.columnSpacing) / Pt.columns
            implicitHeight: Math.round(Style.px(84))

            Rectangle {
                anchors.fill: parent
                color: cell.picked ? Style.selection_bg : "transparent"
                border.width: 1
                border.color: cell.picked ? Style.text_accent : area.containsMouse ? Style.text_fg : Qt.alpha(Style.text_fg, 0.4)
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.round(Style.px(6))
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
                    color: cell.inverted ? Style.selection_fg : Style.text_muted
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
