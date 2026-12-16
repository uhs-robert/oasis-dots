import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme
import qs.features.popups.frames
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
            Layout.preferredWidth: 1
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
            value: root.time_text !== "" ? root.time_text : "--"
        }

        Reticle.ReadingTile {
            in_grid: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            kind: "rate"
            label: "Rate"
            value: root.rate > 0 ? root.rate.toFixed(1) : "--"
            unit: root.rate > 0 ? "W" : ""
            sub: root.state_label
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
                onActivated: root.profile_picked(button.index)
            }
        }
    }
}
