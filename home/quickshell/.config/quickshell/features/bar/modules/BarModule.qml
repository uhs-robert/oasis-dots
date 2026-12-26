import QtQuick
import qs.theme
import qs.features.popups
import qs.styles.reticle.widgets as Reticle
import "../VerticalLayout.js" as VerticalLayout

Item {
    id: root

    property string module_name: ""
    property bool has_popup: true
    property bool compact: false
    property string screen_name: ""
    property int bar_height: 30
    // On a left or right bar. A module lays its content out in a column with ModuleRow and VerticalText; one that does not still draws horizontally.
    property bool vertical: false
    property Item island: null
    property color island_color: Theme.bg_core
    property bool shown: true
    // A module opts in to hover-open by setting this.
    property bool hover_popup: false
    // The module's own gate on top of the opt-in, e.g. nothing to show yet.
    property bool hover_ready: true
    readonly property bool hover_active: root.shown && root.has_popup && root.hover_popup && root.hover_ready
    property string tooltip_text: ""
    property string tooltip_title: module_name
    // For tooltip_text a stranger can write: shown as is, never parsed as rich text.
    property bool tooltip_plain: false
    property bool has_tooltip: true
    // What the full form adds that compact hides, where that can change while hidden (a media title). Auto compact reads it.
    property real compact_hidden: 0
    property bool wash: true
    // A module in alert (battery low, cpu hot) turns the chip's edge to the alert colour, where Style.bar_module_chip draws one, even when Style.bar_module_outline hides the rest edge.
    property bool chip_alert: false
    // A wide text module (directory, media title) opts out of the chip.
    property bool chip: true
    // The width the content may use on a side bar: the bar's thickness less the island's capsule inset, its border on both sides and the air. The floating strip's inset is not taken off: it grows the bar window, the plate stays bar_height thick.
    readonly property real cross: VerticalLayout.cross_width(root.bar_height, Style.bar_capsule + Style.bar_border_width * 2 + VerticalLayout.air_px)
    // Set by a lualine cell: the pointer is anywhere on the cell (lead arrow and padding included), not only on the module.
    property bool cell_hovered: false
    readonly property bool hovered: hover_handler.hovered || root.cell_hovered

    visible: shown

    // The click entry: with hover-open active it goes through the helper so a click pins, or closes without a reopen under the pointer.
    function toggle_popup() {
        if (!root.has_popup) return;
        if (root.hover_active) hover.click();
        else Popups.toggle(root.module_name, root.island, root.island_color, root.screen_name);
    }

    onIslandChanged: if (root.has_popup && root.island) Popups.register_default(root.module_name, root.island, root.island_color, root.screen_name, root)
    Component.onDestruction: if (root.has_popup) Popups.unregister(root.module_name, root.screen_name, root)

    Rectangle {
        // Where the chip shows, the wash sits 1px inside it, as it sat inside the chip when the chip followed the content; its height is the chip's, not the content's.
        anchors.fill: chip_loader.item ? chip_loader : parent
        anchors.margins: chip_loader.item ? 1 : -4
        radius: Style.bar_radius(4)
        color: Style.bar_hover_bg
        opacity: root.wash && hover_handler.hovered ? 0.5 : 0
    }

    // The chip's box, for an effect that marks its edge; it has no size where the style draws no chip.
    readonly property Item chip_box: chip_loader

    Loader {
        id: chip_loader
        active: Style.bar_module_chip && root.chip
        anchors.fill: root.vertical ? parent : undefined
        anchors.left: root.vertical ? undefined : parent.left
        anchors.right: root.vertical ? undefined : parent.right
        anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
        anchors.margins: -5
        // On a top or bottom bar the chip sets its own height, so no module's content makes it taller or shorter than its neighbours. A side bar fills instead, and the fill ignores this.
        height: !root.vertical && item ? item.implicitHeight : 0
        z: -1
        sourceComponent: Reticle.ModuleChip {
            hovered: root.hovered
            alert: root.chip_alert
            outline: Style.bar_module_outline
        }
    }

    HoverPopup {
        id: hover
        popup_name: root.module_name
        module: root
        enabled: root.hover_active
    }

    HoverHandler {
        id: hover_handler
        onHoveredChanged: root.sync_tooltip()
    }

    // The popup replaces the tooltip where hover opens it; also rerun when that eligibility changes under a still pointer.
    function sync_tooltip() {
        if (hover_handler.hovered && root.has_tooltip && !root.hover_active) Tooltip.show(root, root.tooltip_text, root.tooltip_title, root.tooltip_plain);
        else Tooltip.hide(root);
    }
    onHover_activeChanged: root.sync_tooltip()
}
