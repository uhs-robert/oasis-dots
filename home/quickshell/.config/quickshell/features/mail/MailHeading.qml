import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme

// A section heading in the mail popup: the style's MenuSection, except where the style draws that as bare small text.
// There it would read as one more account line, so it is drawn larger, in the title colour, with a rule.
Item {
    id: root

    readonly property var st: Style.for_item(root)

    property string label: ""
    readonly property bool plain: !(root.st.section_rule || root.st.section_line.a > 0 || root.st.section_fade.a > 0 || root.st.section_fold)

    Layout.fillWidth: true
    implicitHeight: root.plain ? plain_label.font.pixelSize + 12 : section.implicitHeight

    MenuSection {
        id: section
        visible: !root.plain
        width: parent.width
        // The label can hold a folder name, which a third party may have chosen.
        textFormat: Text.PlainText
        // A rule style draws its rule as part of the text, so eliding would end every heading in an ellipsis.
        elide: root.st.section_rule ? Text.ElideNone : Text.ElideRight
        label: root.label
    }

    Text {
        id: plain_label
        visible: root.plain
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, parent.width)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: root.label
        color: root.st.title_fg
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-2)
        font.capitalization: Font.AllUppercase
    }

    Rectangle {
        visible: root.plain
        anchors.left: plain_label.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 2
        color: Qt.alpha(root.st.title_fg, 0.45)
    }
}
