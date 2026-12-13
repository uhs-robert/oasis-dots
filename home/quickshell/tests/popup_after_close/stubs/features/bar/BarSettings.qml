pragma Singleton
import QtQuick
import Quickshell

// Stands in for features/bar/BarSettings.qml, of which Popups.qml calls only these two.
Singleton {
    function rule_for(screen) { return null; }
    function position_on(screen_name) { return "top"; }
}
