pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.features.popups
import qs.features.popups.frames

Popup {
    id: root

    popup_name: "screenshot"
    title: "Screenshot"
    // Wide fonts widen the menu rather than elide a label. preferred_width is in design px, the columns are not.
    preferred_width: Math.max(460, Math.ceil((columns.implicitWidth + 24) / Style.scale))
    title_value: Screenshot.recording ? "REC" : "IDLE"
    title_status: true
    // Hands-off (Screenshot.open_menu): no keyboard focus, no mouse. The Screenshot submap presses the keys.
    footer_hint: "Esc close"
    key_help: ""
    body_height: content.implicitHeight + 24

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: columns.implicitHeight

        ScreenshotColumns {
            id: columns
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            rows: Screenshot.menu_rows
            st: root.st
            compact: Style.popup_layout === "reticle"
        }
    }
}
