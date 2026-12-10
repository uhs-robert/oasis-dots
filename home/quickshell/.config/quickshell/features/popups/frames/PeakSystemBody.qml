import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.peak.widgets as Peak

// The body of a Peak system popup: the tick ruler across the top, then the caller's content in a column. The title
// strip above it is the frame's own, so this is a plain Item and never touches the frame. PeakSectionLabel is the
// ruled section label that splits the column.
Item {
    id: root

    default property alias content: column.data

    implicitHeight: ruler.height + column.implicitHeight + Math.round(Style.px(10))

    Peak.TickRuler {
        id: ruler
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: ruler.bottom
        anchors.topMargin: Math.round(Style.px(10))
        spacing: Math.round(Style.px(8))
    }
}
