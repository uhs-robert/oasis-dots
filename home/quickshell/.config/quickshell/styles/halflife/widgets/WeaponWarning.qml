import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.theme

// The HEV suit's warning strip, shared by KeepTabs' Agents and Usage tabs and the System popup.
Rectangle {
    id: root

    property var st: Style
    property color tone: Style.pal.error
    property string text: ""

    implicitHeight: Math.max(label.implicitHeight, 12) + 8
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.alpha(root.tone, 0.13) }
        GradientStop { position: 1; color: "transparent" }
    }

    Rectangle {
        width: 2
        height: parent.height
        color: root.tone
    }

    RowLayout {
        x: 8
        width: parent.width - 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Item {
            Layout.preferredWidth: 13
            Layout.preferredHeight: 12

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillColor: root.tone
                    PathPolyline { path: [Qt.point(6.5, 0), Qt.point(13, 12), Qt.point(0, 12), Qt.point(6.5, 0)] }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -1
                text: "!"
                color: Theme.bg_crust
                font.family: Style.number_font
                font.pixelSize: 9
                font.bold: true
            }
        }

        Text {
            id: label
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: root.text
            color: root.tone
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-5)
            font.bold: true
            font.letterSpacing: 1.3
        }
    }
}
