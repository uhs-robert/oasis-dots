import QtQuick
import qs.features.bar.looks

// The smallest animated look, which also records where the focus went.
AnimatedLook {
    id: root

    property var moves: []

    glyph: 16
    icon_gap: 4
    cell_ms: 200
    icon_ms: 150
    room_ms: 100
    gain_ms: 300
    loss_ms: 300

    onFocus_moved: (from, to) => root.moves.push((from ? from.ws_key : "-") + ">" + to.ws_key)

    delegate: AnimatedCell {
        id: cell
        readonly property alias run: icons
        look: root
        extent: (8 + Math.max(20, icons.length)) * cell.present

        AnimatedIcons {
            id: icons
            cell: cell
            delegate: AnimatedIcon { run: icons }
        }
    }
}
