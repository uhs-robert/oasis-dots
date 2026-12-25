import QtQuick

// Sized from its label as the real chip is, which is all TabRows' layout reads.
Rectangle {
    property string label: ""
    property bool active: false
    property int font_size: 12
    property real base_radius: 4
    property string key: ""
    property int badge_count: 0
    property color badge_color: "transparent"

    signal clicked()

    implicitWidth: text.implicitWidth + 20

    Text {
        id: text
        text: parent.label
        font.pixelSize: parent.font_size
    }
}
