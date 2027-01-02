import QtQuick
import Quickshell
import qs.features.weather

// Harness for run.sh: drives every way WeatherState can be asked to fetch and prints one FAIL line per broken claim.
ShellRoot {
    id: root

    function check(step, name = "Canned Place") {
        // Only the seeded cache sets geo_ms: the fixture overwrites everything else a cache load would leave behind.
        if (WeatherState.location_name !== name || !WeatherState.current || WeatherState.loading || WeatherState.last_attempt_ms !== 0 || WeatherState.geo_ms !== 0)
            console.log("FAIL", step, WeatherState.location_name, WeatherState.loading, WeatherState.last_attempt_ms, WeatherState.geo_ms);
    }

    function act(name) {
        if (name === "start") {
            root.check("start", "Fixture City");
        } else if (name === "refresh") {
            WeatherState.refresh(true);
            root.check("manual refresh", "Fixture City");
        } else if (name === "settings") {
            WeatherState.set_settings({ unit: "celsius", days: 3, location_name: "Canned Place" });
            root.check("settings change");
        } else if (name === "preview") {
            if (!WeatherState.preview_set("rain", false) || WeatherState.preview_name !== "rain" || WeatherState.days[0].cond !== "Moderate rain")
                console.log("FAIL rain preview is not on", WeatherState.preview_name);
            WeatherState.preview_off();
            if (WeatherState.preview_name !== "" || WeatherState.days[0].cond !== "Mainly clear")
                console.log("FAIL the base fixture did not return", WeatherState.preview_name, WeatherState.days[0].cond);
            root.check("preview off");
        } else if (name === "end") {
            // A cache read that lands late still shows here.
            root.check("end");
        } else if (name === "control") {
            // Shows that the request dump run.sh searches does report requests.
            const xhr = new XMLHttpRequest();
            xhr.open("GET", "http://127.0.0.1:9/control");
            xhr.send();
        }
    }

    // Creates the singleton, whose settings files then load.
    Component.onCompleted: WeatherState.refresh_if_due()

    Sequencer {
        active: true
        steps: [["until", "settings_applied"], ["start"], ["refresh"], ["settings"], ["preview"], ["control"], ["wait", 1500], ["end"]]
        act: (name, arg) => root.act(name)
        check: name => WeatherState.local_settings.unit === "fahrenheit"
        onFinished: result => {
            if (result.missed) console.log("FAIL never reached", JSON.stringify(result.missed));
            console.log("DONE");
            Qt.quit();
        }
    }
}
