pragma Singleton
import QtQuick
import Quickshell

// Stand-in for core/PowerSource.qml that the test can unplug.
Singleton {
    property bool on_ac: true
}
