pragma Singleton
import QtQuick
import Quickshell

// Stands in for theme/Theme.qml, of which Popups.qml reads only bg_mantle.
Singleton {
    property color bg_mantle: "black"
}
