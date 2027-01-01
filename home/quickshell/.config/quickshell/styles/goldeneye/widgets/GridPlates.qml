import QtQuick

// Goldeneye's grid_gauge_charge art: ten notched armor plates, each lit once the level is past its middle.
PlateMeter {
    id: root

    property var gauge: null

    value: root.gauge ? root.gauge.value : 0
    lit_at: 0.5
}
