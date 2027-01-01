import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.grid

// One reading in its own bordered tile: a small caps label, the big number with a unit beside it, a sub line and an
// optional block gauge (`gauge` below 0 hides it). Selected draws the accent edge and tint, with the inverse repaint
// CardSlot has. `hot` tints the gauge and the number with `alert` for a reading past its limit.
// Under a style's reading_art, a grid popup's tile is drawn by that widget instead; the properties from `selectable`
// down are read by it alone.
// It is not CardSlot: that fixes a state label over a name and fills its height, and a number with a unit needs neither.
Item {
    id: root

    property string label: ""
    property string value: ""
    property string unit: ""
    property string sub: ""
    property real gauge: -1
    property int blocks: 10
    property bool selected: false
    property bool hot: false
    // Set by the grid popups' views; elsewhere (mail, updates) the tile keeps the Reticle box, caps and gauge in any style.
    property bool in_grid: false
    // What the reading is (charge, cpu, output...), for a style's tile and gauge art (GridTile.kind, GridGauge.kind).
    property string kind: "reading"
    property color alert: Style.pal.error
    // Selecting by pointer is the popup's call; the tile only reports the click.
    property bool clickable: false
    // A level tile (brightness): a press or drag across the tile reports a percent, the wheel reports its event.
    property bool adjustable: false
    property int floor_pct: 0

    // Takes keyboard focus, so it keeps its box as a readout.
    property bool selectable: false
    property bool divided: false
    property bool inline_gauge: false
    // Near its limit but not `hot` yet: the warning color.
    property bool warn: false
    // A muted device; `muted` below is the dim ink.
    property bool silenced: false
    // The bar's icon for this reading; the art sets its `tint` and `highlight`.
    property Component icon_art: null
    property string detail: ""
    property string side: ""
    property int number_size: 40

    readonly property string art: root.in_grid ? Style.reading_art : ""

    readonly property bool inverted: root.selected && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : Style.text_fg
    readonly property color muted: root.inverted ? Style.selection_fg : Style.text_muted
    readonly property int value_size: root.in_grid && Style.grid_number_cap > 0 ? Math.min(Style.fs(9), Style.grid_number_cap) : Style.fs(9)

    // A segmented reading holds the number font's line height and baseline whatever the label font's letters measure,
    // so a tile does not grow when letters appear in it. The unit is padded down onto that baseline: RowLayout's
    // AlignBaseline would add the unit font's descent to the row, which a segment face has none of.
    FontMetrics {
        id: number_metrics
        font.family: Style.number_font
        font.pixelSize: root.value_size
    }

    FontMetrics {
        id: unit_metrics
        font: unit_text.font
    }

    // Rich text with each letter run in the label font, shrunk to unit size where digits sit beside it.
    function with_label_letters(text) {
        const size = /[0-9]/.test(text) ? Math.round(root.value_size * 0.65) : root.value_size;
        return text.replace(/[A-Za-z]+/g, run => "<span style=\"font-family:'" + Style.grid_label_font + "'; font-size:" + size + "px\">" + run + "</span>");
    }

    signal clicked()
    signal moved(int pct)
    signal wheeled(var event)

    implicitHeight: readout.item ? readout.item.implicitHeight : body.implicitHeight + Math.round(Style.px(18)) + 2 * tile.ring
    implicitWidth: Math.round(Style.px(100))

    GridTile {
        id: tile
        anchors.fill: parent
        visible: root.art === "" || root.selectable
        plain: !root.in_grid
        picked: root.selected
        hovered: area.containsMouse && root.clickable
        kind: root.kind
        label: root.in_grid ? Style.grid_cased(root.label) : ""
    }

    ColumnLayout {
        id: body
        visible: root.art === ""
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(Style.px(10)) + tile.ring
        anchors.leftMargin: Math.round(Style.px(10)) + tile.ring + tile.cursor_room
        anchors.topMargin: Math.round(Style.px(8)) + tile.ring
        spacing: Math.round(Style.px(2))

        Text {
            Layout.fillWidth: true
            visible: !tile.label_in_border
            elide: Text.ElideRight
            text: root.in_grid ? Style.grid_cased(root.label) : root.label.toUpperCase()
            textFormat: Text.PlainText
            color: root.muted
            font.family: root.in_grid || Style.number_segmented ? Style.grid_label_font : Style.number_font
            font.pixelSize: Style.fs(-5)
            font.weight: root.in_grid && Style.grid_text_weight > 0 ? Style.grid_text_weight : Font.Normal
            font.letterSpacing: root.in_grid ? Style.grid_tracking : 2
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(Style.px(3))

            Text {
                Layout.preferredHeight: Style.number_segmented ? Math.ceil(number_metrics.height) : -1
                text: Style.number_segmented ? root.with_label_letters(root.value) : root.value
                textFormat: Style.number_segmented ? Text.RichText : Text.PlainText
                color: root.hot && !root.inverted ? root.alert : root.ink
                font.family: Style.number_font
                font.weight: root.in_grid && Style.grid_text_weight > 0 ? Style.grid_text_weight : Font.Normal
                font.pixelSize: root.value_size
            }

            Text {
                id: unit_text
                Layout.alignment: Style.number_segmented ? Qt.AlignTop : Qt.AlignBottom
                Layout.bottomMargin: Style.number_segmented ? 0 : Math.round(Style.px(5))
                Layout.preferredHeight: Style.number_segmented ? Math.ceil(number_metrics.height) : -1
                topPadding: Style.number_segmented ? Math.round(number_metrics.ascent - unit_metrics.ascent) : 0
                visible: root.unit !== ""
                text: root.unit
                textFormat: Text.PlainText
                color: root.muted
                font.family: Style.number_segmented && /[A-Za-z]/.test(root.unit) ? Style.grid_label_font : Style.number_font
                font.pixelSize: Style.fs(-4)
            }

            Item { Layout.fillWidth: true }
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.in_grid ? Style.grid_sub_cased(root.sub) : root.sub.toUpperCase()
            textFormat: Text.PlainText
            color: root.muted
            font.family: root.in_grid || Style.number_segmented ? Style.grid_label_font : Style.number_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: root.in_grid ? Style.grid_sub_tracking / 2 : 1
            // Keeps a tile without a sub line as tall as its row neighbors.
            visible: root.sub !== ""
        }

        Gauge {
            Layout.fillWidth: true
            Layout.topMargin: Math.round(Style.px(3))
            visible: !root.in_grid && root.gauge >= 0
            mode: "blocks"
            blocks: root.blocks
            value: Math.max(0, root.gauge)
            implicitHeight: Math.round(Style.px(8))
            accent: root.hot ? root.alert : root.inverted ? Style.selection_fg : Theme.theme_primary_light
        }

        GridGauge {
            Layout.fillWidth: true
            Layout.topMargin: Math.round(Style.px(3))
            visible: root.in_grid && root.gauge >= 0
            kind: root.kind
            mode: "blocks"
            blocks: root.blocks
            value: Math.max(0, root.gauge)
            implicitHeight: Math.round(Style.px(8))
            hot: root.hot
            on_selection: root.inverted
            accent: root.hot ? root.alert : root.inverted ? Style.selection_fg : Theme.theme_primary_light
        }
    }

    Loader {
        id: readout
        anchors.fill: parent
        active: root.art !== ""
        source: StyleArt.widget_url(root.art)
        onLoaded: item.reading = root
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: root.clickable
        enabled: root.clickable
        onClicked: root.clicked()
        onPressed: mouse => area.report(mouse.x)
        onPositionChanged: mouse => {
            if (area.pressed) area.report(mouse.x);
        }

        function report(x) {
            if (root.adjustable) root.moved(Math.max(root.floor_pct, Math.round(Math.max(0, Math.min(1, x / root.width)) * 100)));
        }
    }

    WheelHandler {
        enabled: root.adjustable
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            root.wheeled(event);
            event.accepted = true;
        }
    }
}
