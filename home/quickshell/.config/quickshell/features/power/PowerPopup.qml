import QtQuick
import qs.theme
import qs.features.popups
import qs.features.popups.frames
import qs.styles.peak.widgets as Peak

Popup {
    id: root

    popup_name: "power"
    preferred_width: root.peak_layout ? 360 : root.st.confirm_layout === "watch" ? 260 : 180
    title_value: root.peak_layout ? "CONFIRM" : ""
    title_status: root.peak_layout || root.st.title_status
    footer_override: root.peak_layout ? "y/Enter confirm · n/Esc cancel" : ""
    footer_hint: "y/Enter confirm · n/Esc cancel"
    body_height: content.implicitHeight + 24

    readonly property bool peak_layout: Style.popup_layout === "peak"

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: confirm_row.implicitHeight + (root.peak_layout ? peak_ruler.height + Style.px(10) : 0)
        focus: true

        Keys.onPressed: event => confirm_row.handle_key(event)

        Peak.TickRuler {
            id: peak_ruler
            visible: root.peak_layout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
        }

        PowerConfirm {
            id: confirm_row
            anchors.horizontalCenter: root.peak_layout ? undefined : parent.horizontalCenter
            anchors.left: root.peak_layout ? parent.left : undefined
            anchors.right: root.peak_layout ? parent.right : undefined
            anchors.top: root.peak_layout ? peak_ruler.bottom : parent.top
            anchors.topMargin: root.peak_layout ? Style.px(10) : 0
            st: root.st
            action: Popups.power_action
            onConfirmed: {
                Power.run(confirm_row.action);
                Popups.close();
            }
            onCancelled: Popups.close()
        }
    }
}
