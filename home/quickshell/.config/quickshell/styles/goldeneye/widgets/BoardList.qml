import QtQuick
import qs.theme

// The table of a status board, drawn from BoardLines.lines: headings are as tall as rows, so every scroll position
// lands on a whole line. A `delegate` reads its line from `modelData`.
Item {
    id: root

    property var lines: []
    property real line_h: 0
    property alias delegate: view.delegate
    readonly property bool scrolls: view.contentHeight > view.height + 0.5
    readonly property real line_width: view.width

    // Scrolls item `index` into view; a group's first item brings its heading too.
    function reveal(index) {
        const at = root.lines.findIndex(l => l.index === index);
        if (at < 0) return;
        if (root.lines[at - 1].head) view.positionViewAtIndex(at - 1, ListView.Contain);
        view.positionViewAtIndex(at, ListView.Contain);
    }

    // A heading on the last visible line would sit alone, its items below the fold.
    function stranded(line_y) {
        return line_y + 2 * root.line_h > view.contentY + view.height + 0.5;
    }

    // Assigned rather than bound: a new array sends a ListView back to the top, and a refresh must not.
    function show_lines() {
        const offset = view.contentY - view.originY;
        view.model = root.lines;
        view.forceLayout();
        view.contentY = view.originY + Math.max(0, Math.min(offset, view.contentHeight - view.height));
    }

    onLinesChanged: root.show_lines()
    Component.onCompleted: root.show_lines()

    ListView {
        id: view
        anchors.fill: parent
        anchors.rightMargin: root.scrolls ? 7 : 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // No current item: the view would otherwise scroll to it on its own, over reveal().
        currentIndex: -1
        onMovementEnded: view.contentY = view.originY + Math.round((view.contentY - view.originY) / root.line_h) * root.line_h
    }

    Rectangle {
        visible: root.scrolls
        anchors.right: parent.right
        y: parent.height * view.visibleArea.yPosition
        width: 2
        height: parent.height * view.visibleArea.heightRatio
        color: Style.wk.mid
    }
}
