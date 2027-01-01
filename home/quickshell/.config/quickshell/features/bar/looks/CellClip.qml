import QtQuick

// Cuts the art of an AnimatedCell to the cell's room along the bar while the room opens or closes. Not the cell itself,
// whose click area a clip would cut too. A child places itself in the cell by taking off this item's own x and y.
Item {
    id: root

    required property Item cell
    // How far the art may stand out of the cell across the bar.
    property int overhang: 4
    readonly property bool upright: root.cell.look.vertical

    x: root.upright ? -root.overhang : 0
    y: root.upright ? 0 : -root.overhang
    width: root.cell.width + (root.upright ? 2 * root.overhang : 0)
    height: root.cell.height + (root.upright ? 0 : 2 * root.overhang)
    clip: root.cell.present < 1
}
