import QtQuick
import QtQuick.Layouts
import qs.theme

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

    readonly property bool inverted: root.selected && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : Style.text_fg
    readonly property color muted: root.inverted ? Style.selection_fg : Style.text_muted

    signal clicked()

    implicitHeight: body.implicitHeight + Math.round(Style.px(18))
    implicitWidth: Math.round(Style.px(100))

    Rectangle {
        anchors.fill: parent
        color: root.selected ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.selected ? Style.text_accent : area.containsMouse && root.clickable ? Style.text_fg : Qt.alpha(Style.text_fg, 0.4)
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(Style.px(10))
        anchors.topMargin: Math.round(Style.px(8))
        spacing: Math.round(Style.px(2))

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.label.toUpperCase()
            color: root.muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: 2
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(Style.px(3))

            Text {
                text: root.value
                color: root.hot && !root.inverted ? root.alert : root.ink
                font.family: Style.number_font
                font.pixelSize: Style.fs(5)
            }

            Text {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: Math.round(Style.px(5))
                visible: root.unit !== ""
                text: root.unit
                color: root.muted
                font.family: Style.number_font
                font.pixelSize: Style.fs(-4)
            }

            Item { Layout.fillWidth: true }
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.sub.toUpperCase()
            color: root.muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: 1
            // Keeps a tile without a sub line as tall as its row neighbors.
            visible: root.sub !== ""
        }

        Gauge {
            Layout.fillWidth: true
            Layout.topMargin: Math.round(Style.px(3))
            visible: root.gauge >= 0
            mode: "blocks"
            blocks: root.blocks
            value: Math.max(0, root.gauge)
            implicitHeight: Math.round(Style.px(8))
            accent: root.hot ? root.alert : root.inverted ? Style.selection_fg : Theme.theme_primary_light
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: root.clickable
        enabled: root.clickable
        onClicked: root.clicked()
    }
}
