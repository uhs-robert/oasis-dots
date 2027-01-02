import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.grid

// A memory-card slot: an outlined box with a small state label over a name, a mark at the top right, and a content
// area below for whatever the caller puts in (a battery, a note). Selected draws the accent edge and tint; `dashed`
// is the empty slot, its name dimmed and its edge broken. In the grid a `key` sits where the mark does, or in the top
// border with the label where the style sets them there (GridTile.label_in_border); `mark_art` draws the mark in place of its glyph.
Item {
    id: root

    property string label: ""
    property color label_color: tile.muted_ink
    property string name: ""
    property string mark: ""
    property Component mark_art: null
    property string key: ""
    // What the slot holds (bt_device, bt_nearby, device...), for a style's tile art (GridTile.kind); `index` is its place in its grid.
    property string kind: "slot"
    property int index: -1
    property bool selected: false
    property bool dashed: false
    // Set by the grid popups' views; elsewhere (overview, launcher) the slot is the square Reticle box.
    property bool in_grid: false
    // Inverse-selection styles repaint a selected slot's text in one color.
    readonly property bool inverted: root.selected && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : Style.text_fg
    readonly property color muted: root.inverted ? Style.selection_fg : tile.muted_ink
    default property alias content: content_area.data
    readonly property alias content_box: content_area

    signal clicked()

    implicitHeight: Math.max(Math.round(Style.px(66)), body.implicitHeight + Style.px(14) + 2 * tile.ring)
    Layout.fillHeight: true

    // A dashed slot without tile art draws no tile, so it keeps its label inside.
    readonly property bool label_on_border: tile.label_in_border && tile.visible
    readonly property string shown_mark: root.mark !== "" ? root.mark : root.label_on_border ? "" : root.key

    GridTile {
        id: tile
        anchors.fill: parent
        plain: !root.in_grid
        visible: !root.dashed || tile.art !== ""
        dashed: root.dashed
        picked: root.selected
        kind: root.kind
        index: root.index
        label: root.in_grid ? root.label : ""
        label_color: root.inverted ? Style.selection_fg : root.label_color
        key: root.in_grid ? root.key : ""
        pointer_over: slot_hover.hovered
    }

    HoverHandler {
        id: slot_hover
        enabled: !root.dashed
    }

    // A dashed edge is short segments along each side.
    Repeater {
        model: root.dashed && tile.art === "" ? 4 : 0

        Item {
            id: side
            required property int index
            readonly property bool horizontal: index < 2
            x: index === 3 ? root.width - 1 : 0
            y: index === 1 ? root.height - 1 : 0
            width: horizontal ? root.width : 1
            height: horizontal ? 1 : root.height

            Repeater {
                model: Math.ceil((side.horizontal ? side.width : side.height) / 6)

                Rectangle {
                    required property int index
                    x: side.horizontal ? index * 6 : 0
                    y: side.horizontal ? 0 : index * 6
                    width: side.horizontal ? 3 : 1
                    height: side.horizontal ? 1 : 3
                    color: Qt.alpha(Style.text_fg, 0.28)
                }
            }
        }
    }

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.leftMargin: Style.px(10) + tile.ring + tile.cursor_room + tile.art_room
        anchors.rightMargin: Style.px(10) + tile.ring
        anchors.topMargin: Style.px(7) + tile.ring
        anchors.bottomMargin: Style.px(7) + tile.ring
        spacing: Style.px(2)

        // A slot with neither label, mark nor name is a bare frame around its content (the launcher's browse cards).
        RowLayout {
            visible: (root.label !== "" && !root.label_on_border) || root.shown_mark !== "" || root.mark_art !== null
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: root.label_on_border ? "" : root.label
                color: root.inverted ? Style.selection_fg : root.label_color
                font.family: root.in_grid ? Style.grid_label_font : Style.number_font
                font.pixelSize: Style.fs(-5)
                font.letterSpacing: root.in_grid ? Style.grid_tracking : 2
            }

            Text {
                visible: root.shown_mark !== "" && root.mark_art === null
                text: root.shown_mark
                color: root.muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(-2)
            }

            Loader {
                active: root.mark_art !== null
                visible: active
                sourceComponent: root.mark_art
            }
        }

        Text {
            visible: root.name !== ""
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.in_grid ? Style.grid_all_cased(root.name) : root.name
            color: root.dashed ? Style.text_dim : root.ink
            font.family: Style.title_font_family
            font.pixelSize: Style.fs(root.dashed ? 0 : 1)
        }

        Item {
            id: content_area
            Layout.fillWidth: true
            Layout.fillHeight: true
            // Not childrenRect: a child centered in this area would feed its own position back into the slot height.
            implicitHeight: content_area.children.reduce((tallest, child) => Math.max(tallest, child.implicitHeight), 0)
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !root.dashed
        onClicked: root.clicked()
    }
}
