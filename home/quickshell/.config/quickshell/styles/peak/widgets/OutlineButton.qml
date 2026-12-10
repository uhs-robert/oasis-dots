import QtQuick
import QtQuick.Layouts
import qs.theme

// An outlined button: a small key box and a label side by side, or with `tall` a glyph over the label and the key box
// in the corner (power confirm, start sessions). Selected or `on` draws the accent edge and tint; `edge` overrides the
// edge and label color for a danger action. The popup owns the key, the button only reports `clicked`.
Item {
    id: root

    property string key: ""
    property string label: ""
    property string glyph: ""
    property string hint: ""
    property bool tall: false
    property bool selected: false
    property bool on: false
    property color edge: "transparent"
    readonly property bool has_edge: root.edge.a > 0

    readonly property bool lit: root.selected || root.on
    readonly property bool inverted: root.lit && Style.selection_inverse
    readonly property color ink: root.inverted ? Style.selection_fg : root.has_edge ? root.edge : root.on ? Style.text_accent : Style.text_fg
    readonly property color muted: root.inverted ? Style.selection_fg : Style.text_muted

    signal clicked()

    implicitHeight: root.tall ? Math.round(Style.px(76)) : Math.round(Style.px(28))
    implicitWidth: root.tall ? Math.round(Style.px(90)) : flat_row.implicitWidth + Math.round(Style.px(20))

    Rectangle {
        anchors.fill: parent
        color: root.lit ? Style.selection_bg : "transparent"
        border.width: 1
        border.color: root.has_edge ? root.edge : root.lit ? Style.text_accent : area.containsMouse ? Style.text_fg : Qt.alpha(Style.text_fg, 0.4)
    }

    component KeyBox: Rectangle {
        property alias text: key_text.text
        visible: key_text.text !== ""
        implicitWidth: Math.max(Math.round(Style.px(15)), key_text.implicitWidth + Math.round(Style.px(8)))
        implicitHeight: Math.round(Style.px(15))
        color: "transparent"
        border.width: 1
        border.color: root.inverted ? Style.selection_fg : Qt.alpha(root.has_edge ? root.edge : Style.text_accent, 0.7)

        Text {
            id: key_text
            anchors.centerIn: parent
            color: root.inverted ? Style.selection_fg : root.has_edge ? root.edge : Style.text_accent
            font.family: Style.number_font
            font.pixelSize: Style.fs(-5)
            font.bold: true
        }
    }

    RowLayout {
        id: flat_row
        visible: !root.tall
        anchors.centerIn: parent
        spacing: Math.round(Style.px(8))

        KeyBox { text: root.key }

        Text {
            text: root.label.toUpperCase()
            color: root.ink
            font.family: Style.number_font
            font.pixelSize: Style.fs(-4)
            font.letterSpacing: 1
        }
    }

    ColumnLayout {
        visible: root.tall
        anchors.centerIn: parent
        spacing: Math.round(Style.px(2))

        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.glyph !== ""
            text: root.glyph
            color: root.ink
            font.family: Style.font_family
            font.pixelSize: Style.fs(5)
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: root.width - Math.round(Style.px(8))
            elide: Text.ElideRight
            text: root.label
            color: root.ink
            font.family: Style.font_family
            font.pixelSize: Style.fs(-3)
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.hint !== ""
            text: root.hint.toUpperCase()
            color: root.muted
            font.family: Style.number_font
            font.pixelSize: Style.fs(-5)
            font.letterSpacing: 1
        }
    }

    KeyBox {
        visible: root.tall && root.key !== ""
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(Style.px(5))
        text: root.key
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
