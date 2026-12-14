pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.features.popups
import "ReticleTray.js" as Pt

// The tray's app menus, held here and not in TrayPopup because LazyPopup destroys the popup once it has closed, and a
// dbusmenu frees its entries as soon as nothing holds its handle. A leaf picked in Reticle's inline menu runs through
// Popups.after_close, so it fires after that teardown: the pick holds the app's menu until the trigger has run, then
// lets it go. The refocus after a left-click activation lives here for the same reason: its timer must outlive the
// popup. With no menu shown, no pick waiting, no flyout open and no refocus pending, it runs nothing.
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

    // The window of a tray item, or null. Tray ids and window classes rarely match exactly (Betterbird_systray_icon vs
    // eu.betterbird.Betterbird), so Pt does the fuzzy match.
    function window_for(item_data) {
        const toplevels = Hyprland.toplevels.values;
        const classes = toplevels.map(t => t.lastIpcObject && t.lastIpcObject.class ? t.lastIpcObject.class : (t.wayland ? t.wayland.appId : ""));
        const at = Pt.find_window(classes, item_data.id, item_data.title);
        return at >= 0 ? toplevels[at] : null;
    }

    function focus_window(t) {
        Hyprland.dispatch("hl.dsp.focus({ window = 'address:0x" + t.address + "' })");
    }

    // Closes the popup, then runs activate_or_focus. The closure is built here, not in the popup, because the popup is
    // destroyed before it runs.
    function activate_after_close(item_data) {
        // Dropped now, not when the close ends: a refocus of another app must not fire while this popup closes.
        refocus_timer.stop();
        refocus_timer.item_data = null;
        Popups.after_close(() => root.activate_or_focus(item_data));
    }

    // Runs once the tray popup's layer is gone: focuses the app's window,
    // or activates the app and refocuses when it has none yet.
    function activate_or_focus(item_data) {
        // A tray item that left while the popup closed stays a truthy JS reference whose methods are gone, so ask the
        // tray whether it still lists the item.
        if (!item_data || SystemTray.items.values.indexOf(item_data) < 0) return;
        // The last click wins: a refocus still pending for another app is dropped.
        refocus_timer.stop();
        refocus_timer.item_data = null;
        const win = root.window_for(item_data);
        if (win) {
            root.focus_window(win);
            return;
        }
        item_data.activate();
        root.refocus_after(item_data);
    }

    // An app hidden to the tray has no window until activate() maps it, so look again after a delay. A second click
    // before this fires replaces the target: the last app clicked gets the focus.
    function refocus_after(item_data) {
        refocus_timer.item_data = item_data;
        refocus_timer.restart();
    }

    Timer {
        id: refocus_timer
        // A QtObject property, so it reads null if the tray item goes away before the timer fires.
        property QtObject item_data: null
        interval: 400
        onTriggered: {
            if (!item_data) return;
            Hyprland.refreshToplevels();
            const win = root.window_for(item_data);
            if (win) root.focus_window(win);
            else console.log("TrayMenu: no window for '" + item_data.id + "' after its activation, nothing to focus");
        }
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
