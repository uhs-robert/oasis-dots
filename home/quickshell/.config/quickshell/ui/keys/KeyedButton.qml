import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.keys
import qs.ui.grid

// An outlined button with a key cap and a label: `[ENTER] OPEN`. The edge is the dim ink; hover, focus or `active` (a
// switch that is on, the current tab) turn it to the accent. A style with chip_outline off paints a focused button
// solid instead, as its other action chips do. Without a `key` the cap is left out. With `tall` it is a tile instead:
// a glyph over the label and a hint line, the key cap in the corner, a selection fill when focused or active, and an
// `edge` color for a danger action (power confirm, the start sessions). The thin form takes an `edge` too: it colors
// the resting border and the label, while a lit button still shows the accent border or the solid fill. A tall button's
// `glyph_art` draws the glyph in place of its font glyph (a style's own icon). With `mark_active` an active tall button
// says ACTIVE over its fill and leaves the accent edge to focus, so the two cannot be mistaken.
Item {
    id: root

    property string key: ""
    property string label: ""
    // The keyboard cursor is on this button.
    property bool focused: false
    // A latched state, such as Do Not Disturb on or the current tab.
    property bool active: false
    property bool mark_active: false
    property bool key_enabled: true
    // The most width the button may take; a longer label is elided. 0 means no limit.
    property real max_width: 0
    property bool tall: false
    // Set by the grid popups' views: the tile and caps then follow the style (Style.grid_*); elsewhere the button keeps the Reticle look in any style.
    property bool in_grid: false
    property string glyph: ""
    property Component glyph_art: null
    property string hint: ""
    property color edge: "transparent"
    readonly property bool has_edge: root.edge.a > 0
    readonly property bool hovered: area.containsMouse
    readonly property bool lit: root.focused || root.hovered
    readonly property bool solid: root.focused && !Style.chip_outline
    // Inverse-selection styles fill a latched button in the selection color, so its label takes the one inverse ink.
    readonly property bool inverted: root.active && Style.selection_inverse
    // The tall tile fills in the selection color for focus as well as for active, so both take the inverse ink.
    readonly property bool tall_lit: root.focused || root.active
    readonly property bool tall_inverted: root.tall_lit && Style.selection_inverse
    readonly property bool marked: root.tall && root.mark_active && root.active
    // The edge color is too faint on a tile whose art fills it blue, so its glyph, label and key cap take a paler one.
    readonly property color tall_edge: tall_tile.ink_lifted ? Qt.tint(root.edge, Qt.alpha(Theme.fg_core, 0.5)) : root.edge
    readonly property color tall_ink: root.marked ? Theme.fg_strong : root.tall_inverted ? Style.selection_fg : root.has_edge ? root.tall_edge : root.active ? Style.text_accent : Style.text_fg
    readonly property color tall_muted: root.tall_inverted ? Style.selection_fg : tall_tile.muted_ink

    signal activated()

    implicitWidth: root.tall ? Math.round(Style.px(90)) : root.max_width > 0 ? Math.min(row.implicitWidth + Style.px(16), root.max_width) : row.implicitWidth + Style.px(16)
    implicitHeight: root.tall ? Math.round(Style.px(76)) : Math.round(Style.px(26))
    opacity: root.key_enabled ? 1 : 0.35

    Rectangle {
        visible: !root.tall
        anchors.fill: parent
        color: root.solid ? Style.chip_pick : root.active ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.lit || root.active ? (root.solid ? Style.chip_pick : Style.text_accent) : root.has_edge ? root.edge : Qt.alpha(Style.text_fg, 0.4)
    }

    RowLayout {
        id: row
        visible: !root.tall
        anchors.centerIn: parent
        width: Math.min(implicitWidth, root.width - Style.px(16))
        spacing: Style.px(7)

        KeyBadge {
            visible: root.key !== ""
            key: root.key
            on_fill: root.lit || root.active
            ink: root.solid ? Style.pal.bg_crust : "transparent"
            font_px: Style.fs(-4)
        }

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: root.label
            color: root.solid ? Style.pal.bg_crust : root.inverted ? Style.selection_fg : root.has_edge ? root.edge : root.active && !root.lit ? Style.text_accent : Style.text_fg
            font.family: root.in_grid ? Style.grid_label_font : Style.number_font
            font.pixelSize: Style.fs(-3)
            // Inside the grid popups the caps follow the style (label_caps); elsewhere the button is always tracked caps.
            font.letterSpacing: root.in_grid ? Style.grid_tracking * 0.75 : 1.5
            font.capitalization: root.in_grid && !Style.grid_upper ? Font.MixedCase : Font.AllUppercase
        }
    }

    Rectangle {
        visible: root.marked && !root.focused
        anchors.fill: parent
        color: Style.selection_bg
    }

    // Outside the grid popups the tile stays the square Reticle box (plain); inside them it takes the style's frame look.
    GridTile {
        id: tall_tile
        visible: root.tall
        anchors.fill: parent
        plain: !root.in_grid
        picked: root.mark_active ? root.focused : root.tall_lit
        hovered: root.hovered
        line_color: root.has_edge ? root.edge : root.marked && !root.focused && !root.hovered ? Style.hairline : tall_tile.base_line
        kind: "button"
        key: root.in_grid ? root.key : ""
    }

    ColumnLayout {
        visible: root.tall
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: tall_tile.cursor_room / 2
        spacing: Math.round(Style.px(2))

        Loader {
            Layout.alignment: Qt.AlignHCenter
            active: root.glyph_art !== null
            visible: active
            sourceComponent: root.glyph_art
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.glyph !== "" && root.glyph_art === null
            text: root.glyph
            color: root.tall_ink
            font.family: Style.font_family
            font.pixelSize: Style.fs(5)
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: root.width - Math.round(Style.px(8))
            // A narrow tile shrinks a long label (Power Off) down to fs(-5) before it elides.
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Style.fs(-5)
            elide: Text.ElideRight
            text: root.in_grid ? Style.grid_all_cased(root.label) : root.label
            color: root.tall_ink
            font.family: Style.font_family
            font.pixelSize: Style.fs(-3)
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.hint !== ""
            text: root.in_grid ? Style.grid_sub_cased(root.hint) : root.hint.toUpperCase()
            color: root.tall_muted
            font.family: root.in_grid ? Style.grid_label_font : Style.number_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: root.in_grid ? Style.grid_sub_tracking / 2 : 1
        }
    }

    // The tile's key cap is a plain box so it can take the edge or the inverse ink, which KeyBadge cannot.
    GridTile {
        visible: root.tall && root.key !== "" && !tall_tile.label_in_border
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(Style.px(5))
        implicitWidth: Math.max(Math.round(Style.px(15)), tall_key.implicitWidth + Math.round(Style.px(8)))
        implicitHeight: Math.round(Style.px(15))
        width: implicitWidth
        height: implicitHeight
        small: true
        plain: !root.in_grid
        line_color: root.tall_inverted ? Style.selection_fg : Qt.alpha(root.has_edge ? root.tall_edge : Style.text_accent, 0.7)

        Text {
            id: tall_key
            readonly property bool in_label_font: Style.number_segmented && /[A-Za-z]/.test(root.key)
            anchors.centerIn: parent
            text: root.key
            color: root.tall_inverted ? Style.selection_fg : root.has_edge ? root.tall_edge : Style.text_accent
            font.family: tall_key.in_label_font ? Style.grid_label_font : Style.number_font
            // The label font draws smaller than the segment face at one size.
            font.pixelSize: Style.fs(tall_key.in_label_font ? -4 : -5)
            font.bold: Style.grid_key_bold
        }
    }

    Text {
        visible: root.marked
        x: Math.round(Style.px(9))
        y: Math.round(Style.px(7))
        text: "ACTIVE"
        color: Style.text_fg
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-5)
        font.bold: true
        font.letterSpacing: 2
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.key_enabled
        onClicked: root.activated()
    }
}
