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

    // The pick waiting for the popup to close. Its own opener, so opening another app's menu meanwhile keeps this one.
    property QtObject pending_item: null
    property QtObject pending_entry: null
    property int pending_index: -1
    property string pending_text: ""
    // Tells a stale after_close call (its pick already ran) from the current one.
    property int pending_serial: 0

    signal flyout_closed

    QsMenuOpener {
        id: shown_opener
        menu: root.shown_item ? root.shown_item.menu : null
    }

    QsMenuOpener {
        id: pending_opener
        menu: root.pending_item ? root.pending_item.menu : null
    }

    function show(item_data) {
        root.shown_item = item_data && item_data.hasMenu ? item_data : null;
    }

    // Closes the popup, then triggers `row` (a row of `rows`) once the popup's layer is gone. A second pick before the
    // first has run fires the first at once: the popup it came from has already closed.
    function trigger_after_close(row, index) {
        if (!root.shown_item || !row) return;
        if (root.pending_index >= 0) root.run_pending(root.pending_serial);
        root.pending_entry = row.entry;
        root.pending_index = index;
        root.pending_text = row.text;
        root.pending_item = root.shown_item;
        const serial = ++root.pending_serial;
        Popups.after_close(() => root.run_pending(serial));
    }

    function run_pending(serial) {
        if (serial !== root.pending_serial || root.pending_index < 0) return;
        // A tray item that left meanwhile nulls pending_item, and its opener then lists nothing.
        const entries = root.pending_item && pending_opener.children ? pending_opener.children.values : [];
        const entry = Pt.resolve_entry(entries, root.pending_entry, root.pending_index, root.pending_text);
        if (entry) entry.triggered();
        else console.warn("TrayMenu: dropped the pick of '" + root.pending_text + "', the app no longer lists it");
        root.pending_index = -1;
        root.pending_item = null;
        root.pending_entry = null;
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

    function open_flyout(handle, source_item) {
        if (!handle || !source_item) return;
        if (flyout.visible) flyout.close();
        flyout.menu = handle;
        flyout.anchor.item = source_item;
        Qt.callLater(() => {
            if (!flyout.visible && flyout.menu) flyout.open();
        });
    }

    function close_flyout() {
        if (flyout.visible) flyout.close();
    }
}
