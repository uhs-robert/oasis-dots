import QtQuick
import qs.theme

// Four corner brackets, with a 1px dark edge all round each one while `cased`.
Item {
    id: root

    property color ink
    property bool cased: false
    property color casing: Qt.alpha(Theme.bg_shadow, 0.8)
    property int arm: 10
    readonly property int thickness: 2

    CornerBrackets {
        visible: root.cased
        anchors.fill: parent
        anchors.margins: -1
        color: root.casing
        inset: 0
        arm: root.arm + 2
        thickness: root.thickness + 2
        all_corners: true
    }

    CornerBrackets {
        anchors.fill: parent
        color: root.ink
        inset: 0
        arm: root.arm
        thickness: root.thickness
        all_corners: true
    }
}
