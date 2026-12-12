import QtQuick
import qs.theme
import qs.features.popups
import qs.features.popups.frames

Popup {
    id: root

    popup_name: "power"
    preferred_width: root.reticle_layout ? 360 : root.st.confirm_layout === "watch" ? 260 : 180
    title_value: root.reticle_layout ? "CONFIRM" : ""
    title_status: root.reticle_layout || root.st.title_status
    footer_override: root.reticle_layout ? "y/Enter confirm · n/Esc cancel" : ""
    footer_hint: "y/Enter confirm · n/Esc cancel"
    body_height: content.implicitHeight + 24

    readonly property bool reticle_layout: Style.popup_layout === "reticle"

    Item {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        implicitHeight: confirm_row.implicitHeight
        focus: true

        Keys.onPressed: event => confirm_row.handle_key(event)

        PowerConfirm {
            id: confirm_row
            anchors.horizontalCenter: root.reticle_layout ? undefined : parent.horizontalCenter
            anchors.left: root.reticle_layout ? parent.left : undefined
            anchors.right: root.reticle_layout ? parent.right : undefined
            anchors.top: parent.top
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
