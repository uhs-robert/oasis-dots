pragma Singleton
import QtQuick
import Quickshell

// Stands in for core/PowerSource.qml; the harness flips on_ac to play losing mains power.
Singleton {
    property bool on_ac: true
}
