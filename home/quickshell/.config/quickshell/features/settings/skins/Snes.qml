import QtQuick
import qs.styles.snes.widgets as Snes
import qs.theme

// SNES: each of the three columns sits in the blue window its popup cards use.
// Layout, keys and focus stay with SettingsPopup; see Default.qml for the slot contract.
QtObject {
    id: skin

    readonly property bool framed_columns: true

    // Rows and panel art are Default's. It is built by URL because Quickshell does not register this folder's types,
    // and held as var so settings-skins reads Default's nav_item, not a second one here.
    readonly property QtObject base: Qt.createComponent("Default.qml").createObject(skin)
    readonly property var nav_item: skin.base.nav_item
    readonly property var panel_art: skin.base.panel_art

    readonly property Component backdrop: Component {
        Item {
            id: art
            property var ctx
            visible: !!art.ctx
            // How far the outer cards reach past the body, into the margin SettingsPopup widens for a framed skin.
            readonly property real pad: Style.px(13)
            readonly property real gap: Style.px(6)
            // The section list and the pane split their gutter evenly. The pane's card then runs up to the panel's, so
            // its scroll carets stay inside it.
            readonly property real split: art.ctx ? Math.round((art.ctx.nav_width + art.ctx.pane_x - art.gap) / 2) : 0
            readonly property real pane_left: art.split + art.gap
            readonly property bool below: !!art.ctx && art.ctx.help_below
            readonly property real panel_left: art.ctx ? art.ctx.panel_x - art.pad : 0
            readonly property real panel_top: art.below ? art.ctx.panel_y - art.pad : -art.pad

            component Card: Snes.SnesTallWindow {
                property real from_x: 0
                property real from_y: 0
                property real to_x: 0
                property real to_y: 0
                // The shadow falls outside the edges given here.
                x: from_x
                y: from_y
                width: to_x - from_x + drop
                height: to_y - from_y + drop
            }

            Card {
                from_x: -art.pad
                from_y: -art.pad
                to_x: art.split
                to_y: art.height + art.pad
            }
            Card {
                from_x: art.pane_left
                from_y: -art.pad
                to_x: art.below ? art.width + art.pad : art.panel_left - art.gap
                to_y: art.below ? art.panel_top - art.gap : art.height + art.pad
            }
            Card {
                from_x: art.below ? art.pane_left : art.panel_left
                from_y: art.panel_top
                to_x: art.width + art.pad
                to_y: art.height + art.pad
            }
        }
    }
}
