import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.frames

// A section rule with an optional note at its right end, which ui/menu/MenuSection has no room for.
RowLayout {
    id: root

    property string label: ""
    property string note: ""
    // A dashed swatch and its name, for a view that marks a second series with an outlined cell.
    property string swatch: ""

    Layout.fillWidth: true
    spacing: 8

    component Line: Rectangle {
        implicitHeight: 2
        color: Qt.alpha(Style.section_fg, 0.6)
    }

    Line {
        implicitWidth: 22
    }

    BenchText {
        text: root.label
        color: Style.section_fg
        font.letterSpacing: 1
    }

    Line {
        Layout.fillWidth: true
    }

    Item {
        visible: root.swatch !== ""
        implicitWidth: 20
        implicitHeight: 8

        DashedOutline {
            anchors.fill: parent
            color: Style.text_fg
        }
    }

    BenchText {
        visible: root.swatch !== ""
        text: root.swatch
        color: Style.text_muted
    }

    BenchText {
        visible: root.note !== ""
        text: root.note
        color: Style.section_fg
    }
}
