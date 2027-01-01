import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.features.bar
import qs.theme
import qs.features.clock
import qs.features.popups.frames
import "BatteryLevel.js" as BatteryLevel
import qs.styles.reticle.widgets as Reticle

// Reticle's battery view: charge, time left and rate as reading tiles, then the brightness and keyboard backlight tiles
// and the power profile buttons. A view over BatteryPopup's state: the popup keeps the keys and the cursor, `selected_kind`
// and `selected_profile` say which tile or button is under it, and a click calls `picked` or `profile_picked`.
ReticleSystemBody {
    id: root

    property bool has_battery: false
    property real percent: 0
    property string state_label: ""
    property string time_text: ""
    property real time_seconds: 0
    property real rate: 0
    property bool charging: false

    property int brightness: 0
    property bool has_kbd: false
    property int kbd: 0

    property bool ppd_available: false
    property var profiles: []
    property int active_profile: -1
    property string selected_kind: ""
    property int selected_profile: -1

    // A style that draws readouts also gets the time as H:MM and the clock time it lands on.
    readonly property bool readouts: Style.reading_art !== ""
    readonly property int minutes_left: Math.round(root.time_seconds / 60)
    readonly property string time_digits: root.minutes_left > 0 ? Math.floor(root.minutes_left / 60) + ":" + String(root.minutes_left % 60).padStart(2, "0") : ""
    readonly property string time_detail: {
        if (!root.has_battery) return "";
        if (root.state_label !== "Full" && root.time_seconds > 0) {
            const at = TimeFormat.format(new Date(Date.now() + root.time_seconds * 1000)).toUpperCase();
            return (root.charging ? "Full by " : "Empty by ") + at;
        }
        return root.charging || root.state_label === "Full" ? "On AC power" : "";
    }
    readonly property string level_variant: {
        if (root.state_label === "Full") return "full";
        if (root.charging) return "charging";
        return "level_" + BatteryLevel.icon_step(root.percent);
    }

    signal picked(string kind)
    signal moved(string kind, int pct)
    signal wheeled(string kind, var event)
    signal profile_picked(int index)

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Reticle.ReadingTile {
            in_grid: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: root.readouts ? 1.35 : 1
            number_size: 46
            icon_art: Component {
                BarIcon {
                    name: "battery"
                    variant: root.level_variant
                    glyph_size: Math.round(Style.px(27))
                }
            }
            detail: root.has_battery ? "" : "No battery"
            kind: "charge"
            label: "Charge"
            value: root.has_battery ? String(Math.round(root.percent)) : "--"
            unit: root.has_battery ? "%" : ""
            sub: root.has_battery ? "" : "No battery"
            gauge: root.has_battery ? root.percent / 100 : -1
            hot: root.has_battery && root.percent <= 20 && !root.charging
            alert: Style.pal.warning
        }

        Reticle.ReadingTile {
            in_grid: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            kind: "time"
            label: root.charging ? "Until full" : "Time left"
            value: (root.readouts ? root.time_digits : root.time_text) || "--"
            unit: root.readouts && root.time_digits !== "" ? "H" : ""
            detail: root.time_detail
            divided: true
            number_size: 34
        }

        Reticle.ReadingTile {
            in_grid: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            kind: "rate"
            label: "Rate"
            value: root.rate > 0 ? root.rate.toFixed(1) : "--"
            unit: root.rate > 0 || root.readouts ? "W" : ""
            sub: root.state_label
            detail: root.state_label
            divided: true
            number_size: 34
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        Reticle.ReadingTile {
            in_grid: true
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            clickable: true
            adjustable: true
            floor_pct: 1
            kind: "brightness"
            selectable: true
            // Half a row is too narrow for the meter beside the number.
            inline_gauge: !root.has_kbd
            number_size: 34
            icon_art: Component {
                BarIcon {
                    name: "brightness"
                    variant: "on"
                    glyph_size: Math.round(Style.px(27))
                }
            }
            label: "Brightness"
            value: String(root.brightness)
            unit: "%"
            gauge: root.brightness / 100
            selected: root.selected_kind === "brightness"
            onClicked: root.picked("brightness")
            onMoved: pct => root.moved("brightness", pct)
            onWheeled: event => root.wheeled("brightness", event)
        }

        Reticle.ReadingTile {
            in_grid: true
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: root.has_kbd
            clickable: true
            adjustable: true
            kind: "keyboard"
            selectable: true
            number_size: 34
            label: "Keyboard"
            value: String(root.kbd)
            unit: "%"
            gauge: root.kbd / 100
            selected: root.selected_kind === "kbd"
            onClicked: root.picked("kbd")
            onMoved: pct => root.moved("kbd", pct)
            onWheeled: event => root.wheeled("kbd", event)
        }
    }

    ReticleSectionLabel {
        in_grid: true
        label: root.ppd_available ? "Power profile" : "power-profiles-daemon not running"
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.ppd_available
        spacing: Math.round(Style.px(8))

        Repeater {
            model: root.ppd_available ? root.profiles : []

            KeyedButton {
                id: button
                in_grid: true
                required property var modelData
                required property int index

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                tall: true
                implicitHeight: Math.round(Style.px(52))
                key: button.modelData.key
                label: button.modelData.label
                focused: root.selected_profile === button.index
                active: root.active_profile === button.modelData.value
                mark_active: root.readouts
                onActivated: root.profile_picked(button.index)
            }
        }
    }
}
