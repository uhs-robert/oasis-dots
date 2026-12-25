import QtQuick
import qs.theme
import qs.features.popups
import qs.features.popups.frames

Popup {
    id: root

    popup_name: "power"
    preferred_width: root.reticle_layout ? 360 : root.tiles ? Style.grid_width("power", 360) : root.st.confirm_layout === "watch" ? 260 : 180
    title_value: root.reticle_layout ? "CONFIRM" : root.tiles ? Style.grid_cased("Confirm") : ""
    title_status: root.wide || root.st.title_status
    footer_override: root.wide ? root.footer_hint : ""
    footer_hint: root.tiles ? "y/Enter confirm · n/Esc back" : "y/Enter confirm · n/Esc cancel"
    body_height: content.implicitHeight + 24

    readonly property bool reticle_layout: Style.popup_layout === "reticle"
    // The Start menu's tiles, gated as there; the watch prompt stays its own.
    readonly property bool tiles: Style.grid && !root.reticle_layout && root.st.confirm_layout !== "watch"
    // Either tile view fills the popup; the text and watch prompts are centered.
    readonly property bool wide: root.tiles || root.reticle_layout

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
            anchors.horizontalCenter: root.wide ? undefined : parent.horizontalCenter
            anchors.left: root.wide ? parent.left : undefined
            anchors.right: root.wide ? parent.right : undefined
            anchors.top: parent.top
            st: root.st
            grid: root.tiles
            action: Popups.power_action
            onConfirmed: {
                Power.run(confirm_row.action);
                Popups.close();
            }
            onCancelled: Popups.close()
        }
    }
}
