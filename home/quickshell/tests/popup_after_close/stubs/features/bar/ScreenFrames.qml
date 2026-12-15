pragma Singleton
import QtQuick
import Quickshell

// Stands in for features/bar/ScreenFrames.qml, of which Popups.qml calls only layout_for_name. The harness flips `framed`.
Singleton {
    property bool framed: true
    function layout_for_name(screen_name) { return framed ? ({}) : null; }
}
