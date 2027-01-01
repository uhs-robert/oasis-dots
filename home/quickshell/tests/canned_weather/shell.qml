import QtQuick
import Quickshell
import qs.features.weather

// Harness for run.sh: drives every way WeatherState can be asked to fetch and prints one FAIL line per broken claim.
ShellRoot {
    id: root

    function check(step) {
        if (WeatherState.location_name !== "Canned Place" || !WeatherState.current || WeatherState.loading || WeatherState.last_attempt_ms !== 0)
            console.log("FAIL", step, WeatherState.location_name, WeatherState.loading, WeatherState.last_attempt_ms);
    }

    // Creates the singleton now, so its settings files, which load asynchronously, are in by the time the timer fires.
    Component.onCompleted: WeatherState.refresh_if_due()

    Timer {
        interval: 500
        running: true
        onTriggered: {
            root.check("start");
            WeatherState.refresh(true);
            root.check("manual refresh");
            WeatherState.set_settings({ unit: "celsius", days: 3 });
            root.check("settings change");
            WeatherState.preview_set("rain", false);
            WeatherState.preview_off();
            root.check("preview off");

            // Shows that the request dump run.sh searches does report requests.
            const xhr = new XMLHttpRequest();
            xhr.open("GET", "http://127.0.0.1:9/control");
            xhr.send();
            quit.start();
        }
    }

    Timer {
        id: quit
        interval: 1500
        onTriggered: {
            console.log("DONE");
            Qt.quit();
        }
    }
}
