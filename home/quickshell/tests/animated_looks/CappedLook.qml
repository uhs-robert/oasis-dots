import QtQuick
import qs.features.bar.looks

// A generic look's cells and icon run, which drop a closed window at once.
SwitchingLook {
    id: root

    delegate: SwitchingCell {
        id: cell
        readonly property alias run: icons
        look: root
        extent: icons.length + 10

        IconRun {
            id: icons
            cell: cell
        }
    }
}
