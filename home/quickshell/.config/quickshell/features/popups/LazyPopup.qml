import QtQuick
import Quickshell

// Builds its popup on open, or for the early map of a hover (Popups.warm), and drops it once its window has unmapped.
LazyLoader {
    id: root

    required property string name

    // Latched from the popup's visibility; reading item.visible in the binding loops through active.
    property bool showing: false

    active: Popups.load_name === root.name || Popups.warm_name === root.name || root.showing

    // A named property, since LazyLoader's default property is the popup itself.
    property Connections watch: Connections {
        target: root.item
        ignoreUnknownSignals: true
        function onVisibleChanged() {
            root.showing = !!root.item && root.item.visible;
        }
    }
}
