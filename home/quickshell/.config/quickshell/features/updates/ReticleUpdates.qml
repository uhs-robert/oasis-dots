pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme
import qs.features.popups.frames
import qs.styles.reticle.widgets as Reticle

// Reticle's updates view: Total, Official and AUR tiles (the two sources pick the sub view), the current list as a
// two-column grid of name and new version, and the Update all, Refresh and Reminders buttons. A view over
// UpdatesPopup's state: the popup keeps every key, `columns` is the grid width its h/j/k/l step uses, and the list
// scrolls to `reveal`.
ReticleSystemBody {
    id: root

    property int total: 0
    property var official: []
    property var aur: []
    property int sub: 0
    property var items: []
    property int selected: 0
    property bool reminders_off: false
    property string status: ""
    property bool status_warn: false
    property string error: ""
    readonly property int columns: 2

    signal sub_picked(int index)
    signal item_picked(int index)
    signal update_all()
    signal refresh()
    signal reminders()

    function reveal(index) {
        grid.positionViewAtIndex(index, GridView.Contain);
    }

    // Block gauge of the share a source holds of the total.
    function share(count) {
        return root.total > 0 ? count / root.total : 0;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Reticle.ReadingTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            label: "Total"
            value: String(root.total)
            sub: root.status
            hot: root.status_warn
            alert: Style.pal.warning
        }

        Reticle.ReadingTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            clickable: true
            label: "Official"
            value: String(root.official.length)
            gauge: root.share(root.official.length)
            selected: root.sub === 0
            onClicked: root.sub_picked(0)
        }

        Reticle.ReadingTile {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            clickable: true
            label: "AUR"
            value: String(root.aur.length)
            gauge: root.share(root.aur.length)
            selected: root.sub === 1
            onClicked: root.sub_picked(1)
        }
    }

    ReticleSectionLabel {
        label: (root.sub === 0 ? "Official" : "AUR") + " / " + root.items.length
    }

    // One height whatever the list holds, so the popup does not resize between sub views.
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.px(180)

        Text {
            anchors.centerIn: parent
            visible: root.items.length === 0
            wrapMode: Text.WordWrap
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: root.error !== "" ? root.error : "Up to date"
            color: root.error !== "" ? Style.pal.warning : Style.text_dim
            font.family: Style.font_family
            font.pixelSize: Style.fs(-1)
        }

        GridView {
            id: grid
            anchors.fill: parent
            clip: true
            interactive: false
            visible: root.items.length > 0
            model: root.items
            cellWidth: Math.floor(grid.width / root.columns)
            cellHeight: Math.round(Style.px(28))

            delegate: Item {
                id: cell
                required property var modelData
                required property int index

                readonly property bool picked: cell.index === root.selected
                readonly property bool inverted: cell.picked && Style.selection_inverse

                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    visible: cell.picked
                    color: Style.selection_bg
                    border.width: 1
                    border.color: Style.text_accent
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Math.round(Style.px(8))
                    anchors.rightMargin: Math.round(Style.px(8))
                    spacing: Math.round(Style.px(6))

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        text: cell.modelData.name
                        color: cell.inverted ? Style.selection_fg : Style.text_fg
                        font.family: Style.font_family
                        font.pixelSize: Style.fs(-2)
                    }

                    // Long versions shrink from the left so the new version stays visible.
                    Text {
                        Layout.maximumWidth: cell.width * 0.45
                        elide: Text.ElideLeft
                        text: cell.modelData.new
                        color: cell.inverted ? Style.selection_fg : Style.text_muted
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-3)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.item_picked(cell.index)
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        KeyedButton {
            key: "u"
            label: "Update all"
            active: true
            onActivated: root.update_all()
        }

        KeyedButton {
            key: "r"
            label: "Refresh"
            onActivated: root.refresh()
        }

        KeyedButton {
            key: "t"
            label: root.reminders_off ? "Reminders off" : "Reminders on"
            onActivated: root.reminders()
        }

        Item { Layout.fillWidth: true }
    }
}
