import QtQuick
import qs.theme
import "Visor.js" as Visor

// The `/` search line of a visor view, drawn by the popup inside the column so it stays clear of the cut corners.
Rectangle {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property string query: ""
    property bool typing: false
    property int match_count: 0
    // The cursor's place among the matches, -1 while it is on none.
    property int match_position: -1

    readonly property bool no_match: root.query !== "" && root.match_count === 0

    implicitHeight: Math.round(28 * root.u)
    color: root.colors.ink
    border.width: 2
    border.color: root.colors.cursor

    VisorText {
        id: slash
        x: 10 * root.u
        anchors.verticalCenter: parent.verticalCenter
        tone: "cursor"
        text: "/"
    }

    VisorText {
        id: query_text
        x: 24 * root.u
        width: Math.min(implicitWidth, count.x - x - 18 * root.u)
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideLeft
        text: root.query
    }

    Rectangle {
        visible: root.typing
        x: query_text.x + query_text.width + 2 * root.u
        anchors.verticalCenter: parent.verticalCenter
        width: 8 * root.u
        height: 16 * root.u
        color: root.colors.cursor
    }

    VisorText {
        id: count
        x: parent.width - width - 10 * root.u
        anchors.verticalCenter: parent.verticalCenter
        size: 12.5
        tone: root.no_match ? "red" : "soft"
        text: root.query === "" ? "" : root.no_match ? "NO MATCH" : (root.match_position >= 0 ? root.match_position + 1 : "-") + "/" + root.match_count
    }
}
