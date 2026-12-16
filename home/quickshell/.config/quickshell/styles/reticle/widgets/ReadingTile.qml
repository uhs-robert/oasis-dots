import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.grid

// One reading in its own bordered tile: a small caps label, the big number with a unit beside it, a sub line and an
// optional block gauge (`gauge` below 0 hides it). Selected draws the accent edge and tint, with the inverse repaint
// CardSlot has. `hot` tints the gauge and the number with `alert` for a reading past its limit.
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
    property color alert: Style.pal.error
    // Selecting by pointer is the popup's call; the tile only reports the click.
    property bool clickable: false
    // A level tile (brightness): a press or drag across the tile reports a percent, the wheel reports its event.
    property bool adjustable: false
    property int floor_pct: 0

    readonly property bool inverted: root.selected && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : Style.text_fg
    readonly property color muted: root.inverted ? Style.selection_fg : Style.text_muted

    signal clicked()
    signal moved(int pct)
    signal wheeled(var event)

    implicitHeight: body.implicitHeight + Math.round(Style.px(18)) + 2 * tile.ring
    implicitWidth: Math.round(Style.px(100))

    GridTile {
        id: tile
        anchors.fill: parent
        plain: !Style.grid
        picked: root.selected
        hovered: area.containsMouse && root.clickable
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(Style.px(10)) + tile.ring
        anchors.topMargin: Math.round(Style.px(8)) + tile.ring
        spacing: Math.round(Style.px(2))

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: Style.grid_cased(root.label)
            textFormat: Text.PlainText
            color: root.muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: Style.grid_tracking
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(Style.px(3))

            Text {
                text: root.value
                textFormat: Text.PlainText
                color: root.hot && !root.inverted ? root.alert : root.ink
                font.family: Style.number_font
                font.pixelSize: Style.grid_number_cap > 0 ? Math.min(Style.fs(9), Style.grid_number_cap) : Style.fs(9)
            }

            Text {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: Math.round(Style.px(5))
                visible: root.unit !== ""
                text: root.unit
                textFormat: Text.PlainText
                color: root.muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
            }

            Item { Layout.fillWidth: true }
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: Style.grid_cased(root.sub)
            textFormat: Text.PlainText
            color: root.muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: Style.grid_tracking / 2
            // Keeps a tile without a sub line as tall as its row neighbors.
            visible: root.sub !== ""
        }

        GridGauge {
            Layout.fillWidth: true
            Layout.topMargin: Math.round(Style.px(3))
            visible: root.gauge >= 0
            mode: "blocks"
            blocks: root.blocks
            value: Math.max(0, root.gauge)
            implicitHeight: Math.round(Style.px(8))
            hot: root.hot
            on_selection: root.inverted
            accent: root.hot ? root.alert : root.inverted ? Style.selection_fg : Theme.theme_primary_light
        }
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
