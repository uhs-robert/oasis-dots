pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property var alerts: []

    function fmt_location_time(date) {
        return "7:00am";
    }
}
