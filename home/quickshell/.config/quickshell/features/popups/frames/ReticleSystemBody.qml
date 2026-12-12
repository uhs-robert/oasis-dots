import QtQuick
import QtQuick.Layouts
import qs.theme

// The body of a Reticle system popup: the caller's content in a column. The title
// strip above it is the frame's own, so this is a plain Item and never touches the frame. ReticleSectionLabel is the
// ruled section label that splits the column.
Item {
    id: root

    default property alias content: column.data

    implicitHeight: column.implicitHeight

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Math.round(Style.px(8))
    }
}
