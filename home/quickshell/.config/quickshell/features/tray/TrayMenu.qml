pragma Singleton
import QtQuick
import Quickshell
import qs.features.popups
import "ReticleTray.js" as Pt

// The tray's app menus, held here and not in TrayPopup because LazyPopup destroys the popup once it has closed, and a
// dbusmenu frees its entries as soon as nothing holds its handle. A leaf picked in Reticle's inline menu runs through
// Popups.after_close, so it fires after that teardown: the pick holds the app's menu until the trigger has run, then
// lets it go. With no menu shown, no pick waiting and no flyout open, it holds no menu and runs nothing.
Singleton {
    id: root

    // The app whose menu Reticle's inline view lists; TrayPopup sets it and clears it when the view or the popup goes.
    property QtObject shown_item: null
    readonly property var rows: !shown_opener.children ? [] : shown_opener.children.values.map(e => ({
        entry: e,
        text: e.text,
        separator: e.isSeparator,
        enabled: e.enabled,
        check: e.buttonType === QsMenuButtonType.RadioButton ? "radio" : e.buttonType === QsMenuButtonType.CheckBox ? "box" : "",
        checked: e.checkState === Qt.Checked,
        submenu: e.hasChildren
    }))

    signal flyout_closed

    QsMenuOpener {
        id: shown_opener
        menu: root.shown_item ? root.shown_item.menu : null
    }

    // One per pick waiting for its popup to close: its own opener holds the app's menu, so the pick survives the
    // popup's teardown and another app's menu opening meanwhile.
    Component {
        id: held_pick

        QsMenuOpener {
            property QtObject entry: null
            property int index: -1
            property string text: ""
        }
    }

    function show(item_data) {
        root.shown_item = item_data && item_data.hasMenu ? item_data : null;
    }

    // Closes the popup, then triggers `row` (a row of `rows`) once the popup's layer is gone. Popups.after_close queues
    // its calls, so a second pick from a reopened popup waits too, and the picks run in order.
    function trigger_after_close(row, index) {
        if (!root.shown_item || !row) return;
        const pick = held_pick.createObject(root, {
            menu: root.shown_item.menu,
            entry: row.entry,
            index: index,
            text: row.text
        });
        Popups.after_close(() => root.run_pick(pick));
    }

    function run_pick(pick) {
        // A tray item that left meanwhile takes its menu with it, and the opener then lists nothing.
        const entries = pick.children ? pick.children.values : [];
        const entry = Pt.resolve_entry(entries, pick.entry, pick.index, pick.text);
        if (entry) entry.triggered();
        else console.warn("TrayMenu: dropped the pick of '" + pick.text + "': its entry is gone and no single entry has its label");
        pick.destroy();
    }

    // The native flyout, for the styles without the inline view and for submenus. `handle` is an app's menu or a
    // submenu entry, `source_item` the row it opens beside.
    QsMenuAnchor {
        id: flyout
        anchor.edges: Edges.Bottom | Edges.Left
        anchor.gravity: Edges.Bottom | Edges.Right
        anchor.adjustment: PopupAdjustment.SlideX | PopupAdjustment.FlipX | PopupAdjustment.FlipY
        onClosed: {
            flyout.menu = null;
            flyout.anchor.item = null;
            root.flyout_closed();
        }
    }

    // The close handler clears the menu, so the new one is set right before open(), after any flyout it replaces has
    // closed.
    function open_flyout(handle, source_item) {
        if (!handle || !source_item) return;
        if (flyout.visible) flyout.close();
        Qt.callLater(() => {
            if (flyout.visible) flyout.close();
            flyout.menu = handle;
            flyout.anchor.item = source_item;
            flyout.open();
        });
    }

    function close_flyout() {
        if (flyout.visible) flyout.close();
    }
}
