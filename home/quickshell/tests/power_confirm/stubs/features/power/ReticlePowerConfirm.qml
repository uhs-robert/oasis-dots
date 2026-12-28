import QtQuick
import QtQuick.Layouts

ColumnLayout {
    property string action: ""
    property bool in_grid: false
    property string question: ""
    signal confirmed()
    signal cancelled()

    MouseArea {
        implicitWidth: 10
        implicitHeight: 10
    }
}
