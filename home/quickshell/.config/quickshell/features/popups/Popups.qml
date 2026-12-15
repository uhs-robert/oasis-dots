pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.core
import qs.theme
import qs.features.bar
import "HoverPolicy.js" as Policy

Singleton {
    id: root

    property string open_name: ""
    // The open popup once it has finished drawing in; empty while it animates, and while nothing is open.
    property string settled_name: ""
    // A popup still animating out after close(); its layer is mapped until this clears.
    property string closing_name: ""
    // Set just before open_name, so a LazyPopup builds its popup closed and sees the open as a change.
    property string load_name: ""
    property var open_anchor: null
    property color open_color: Theme.bg_mantle
    property string open_screen_name: ""
    // While set, the open popup and the scrim take no keyboard focus and no pointer input, so IPC can show one on a screen the owner is not using.
    // Cleared by every open() that does not ask for it, and by close().
    property bool hands_off: false
    // Whether the open popup holds the keyboard: Popup.qml gives a hands-off popup none. A passive popup is never the open one.
    readonly property bool takes_keyboard: open_name !== "" && open_screen_name !== "" && !hands_off
    // Whether the open popup has the keyboard: a hover-opened one (keyboard_off) takes none. A window an after_close
    // action opens while this holds is left unfocused, so the queue waits for it to clear.
    readonly property bool holds_after_close: root.takes_keyboard && !root.keyboard_off
    // Asks the open popup for the keyboard; it holds it Exclusive until the window is active, then lets go.
    property bool grab_keyboard: false
    // focus_open asks the open popup to drop its grab at once when its window already has the keyboard.
    signal refuse_needless_grab()
    // Popup name to reopen on Backspace, e.g. "start" for popups opened from the Start menu.
    property string back_name: ""
    // The popup the pointer is over right now (Popup.qml reports it), so a module's hover helper can tell the pointer moving onto its popup from leaving.
    property string hover_name: ""
    // The HoverPopup that hover-opened the open popup; null when nothing did or once it is pinned. Two modules can share a popup name (system:cpu and system:memory), so only this one reads the open as its own.
    // A sibling reads an open popup with no owner as an outside open and pins, so close() clears it only after open_name has moved, and a HoverPopup's pinned open only after Popups.open(). Every other open (key, IPC, walk, back) clears it too, or the stale owner would make the module of a key-opened popup read it as not its own.
    property var hover_owner: null
    // A hover swap in flight (HoverPopup, `swap`): { name, to, screen_name, extent }, set by open() before open_name
    // moves and cleared once the outgoing window `name` hides. The outgoing popup fades instead of folding up and the
    // incoming one `to` grows from the outgoing one's drawn `extent` instead of dropping, so the panel stays out.
    property var swap_from: null
    // Asks the outgoing popup for its drawn extent, which only its window knows; it answers through report_swap_extent.
    signal measure_swap(string name)
    function report_swap_extent(name, extent) {
        if (root.swap_from && root.swap_from.name === name) root.swap_from = Object.assign({}, root.swap_from, { extent: extent });
    }
    function swap_done(name) {
        if (root.swap_from && root.swap_from.name === name) root.swap_from = null;
    }
    // How far each popup grows the island it hangs from, by popup name: { island, grow } (Popup.island_grow). Keyed by
    // name, not one value for the open popup, so a swap never shows the outgoing popup's growth on the incoming one's
    // island; the island is kept with it, so the same popup reopened on another island never grows the old one.
    property var island_grows: ({})
    function report_island_grow(name, island, grow) {
        const was = root.island_grows[name];
        if (was && was.island === island && was.grow === grow) return;
        const next = Object.assign({}, root.island_grows);
        next[name] = { island: island, grow: grow };
        root.island_grows = next;
    }
    // A hidden window sends no leave, so each open starts from "not over it".
    onOpen_nameChanged: {
        root.hover_name = "";
        root.keyboard_off = false;
    }
    // A queue held by a popup with the keyboard waits for it to let go, so the safety net counts from here.
    onHolds_after_closeChanged: if (!root.holds_after_close && root.after_close_queue.length > 0) after_close_fallback.restart()
    // A press inside the open popup: a hover-opened popup is then pinned (HoverPopup listens).
    signal popup_pressed(string name)
    function set_popup_hover(name, hovered) {
        if (hovered) root.hover_name = name;
        else if (root.hover_name === name) root.hover_name = "";
    }

    // The screen whose bar the pointer is over, anywhere on it (Bar reports it), so a hover helper can tell the pointer crossing the gap to the next module from leaving the bar.
    property string bar_hover_screen: ""
    function set_bar_hover(screen_name, hovered) {
        if (hovered) root.bar_hover_screen = screen_name;
        else if (root.bar_hover_screen === screen_name) root.bar_hover_screen = "";
    }

    // The popup a hover is about to open (HoverPopup, pending): its window maps early and empty so the open finds it
    // mapped (Popup.qml, warm_up). The popup is built for it like for an open and dropped when the hover ends.
    // `warm_owner` is the HoverPopup that asked, so another module's late leave cannot cancel a newer warm.
    property string warm_name: ""
    property var warm_anchor: null
    property color warm_color: Theme.bg_mantle
    property string warm_screen_name: ""
    property var warm_owner: null
    // The early map of the popup moved to another module or screen while it was already warm, announced once every field
    // has its new value.
    signal warm_retargeted()
    // Only a drawer is slow to map, so a screen with no frame never warms. Never on battery, where nothing extra runs
    // (README, Development), and never over an open popup. Never while an after_close queue waits: a warm window's unmap
    // sends the same closelayer event as the popup the queue waits on, and would run the queue before that popup is gone.
    function warm(owner, name, anchor_item, color, screen_name) {
        if (!PowerSource.on_ac || root.open_name !== "" || root.after_close_queue.length > 0 || !anchor_item || !screen_name) return;
        if (ScreenFrames.layout_for_name(screen_name) === null) return;
        const retarget = root.warm_name === name;
        root.warm_owner = owner;
        root.warm_anchor = anchor_item;
        root.warm_color = color || Theme.bg_mantle;
        root.warm_screen_name = screen_name;
        root.warm_name = name;
        if (retarget) root.warm_retargeted();
    }
    // Mains power lost while a hover waits: the warm goes, so nothing stays built or mapped on battery.
    Connections {
        target: PowerSource
        function onOn_acChanged() {
            if (!PowerSource.on_ac) root.clear_warm();
        }
    }
    function unwarm(owner) {
        if (root.warm_owner === owner) root.clear_warm();
    }
    function clear_warm() {
        root.warm_name = "";
        root.warm_screen_name = "";
        root.warm_anchor = null;
        root.warm_owner = null;
    }

    // A hover-opened popup takes no keyboard until it is pinned (see HoverPopup); every other open takes it as before.
    property bool keyboard_off: false

    // The Power action the "power" popup asks to confirm.
    property string power_action: ""

    // screen_name -> { module_name: { item, color } }, so each bar keeps its own anchors.
    property var default_anchors: ({})

    // screen_name -> { bar edge: ordered popup names in that bar's order }, kept by each Bar for Ctrl+H/L walking.
    property var popup_order: ({})

    // The edge of the bar an anchor sits on: the anchor is an island body, whose parent Island knows its bar's edge. Without
    // one (an unanchored popup) the screen's first bar's edge.
    function bar_edge_of(anchor_item, screen_name) {
        const island = anchor_item ? anchor_item.parent : null;
        return island && typeof island.edge === "string" ? island.edge : BarSettings.position_on(screen_name);
    }

    // The bar the open popup hangs from, whose walk order the walk keys follow.
    readonly property string open_edge: root.bar_edge_of(root.open_anchor, root.open_screen_name)

    function order_on(screen_name, edge) {
        const orders = root.popup_order[screen_name];
        return orders && orders[edge] || [];
    }

    // Lets a module register the item/color its popup anchors to when opened without a click (IPC).
    // `owner` is the registering module; it defaults to the anchor item (the clock has no module).
    function register_default(name, item, color, screen_name, owner, back_to) {
        if (!default_anchors[screen_name]) default_anchors[screen_name] = {};
        default_anchors[screen_name][name] = { item: item, color: color, owner: owner || item, back_to: back_to || "" };
    }

    function register_order(screen_name, edge, names) {
        if (!popup_order[screen_name]) popup_order[screen_name] = {};
        popup_order[screen_name][edge] = names;
    }

    // Called when a bar is destroyed so a popup never anchors to a deleted item.
    function unregister_screen(screen_name) {
        if (open_screen_name === screen_name) close();
        delete default_anchors[screen_name];
        delete popup_order[screen_name];
    }

    // Removes an entry only if its owner registered it: a rebuilt module shares the island
    // item with the one being destroyed, so matching on the item would drop the new entry.
    function unregister(name, screen_name, owner) {
        const entry = default_anchors[screen_name] && default_anchors[screen_name][name];
        if (!entry || entry.owner !== owner) return;
        delete default_anchors[screen_name][name];
        if (open_screen_name === screen_name && open_name === name) close();
    }

    // Quickshell nulls a JS reference to a QObject once it's destroyed, so a plain truthy check finds stale entries.
    function find_in_screen(screen_name, name) {
        const entry = default_anchors[screen_name] && default_anchors[screen_name][name];
        return entry && entry.item ? Object.assign({ screen_name: screen_name }, entry) : null;
    }

    // Prefers the focused monitor's bar, falling back to any bar that has this module.
    function find_default(name) {
        const focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        if (focused) {
            const found = root.find_in_screen(focused, name);
            if (found) return found;
            const screen = Quickshell.screens.find(s => s.name === focused);
            const rule = screen ? BarSettings.rule_for(screen) : null;
            if (screen && (!rule || rule.bar === false)) return null;
        }
        for (const screen_name in default_anchors) {
            const found = root.find_in_screen(screen_name, name);
            if (found) return found;
        }
        return null;
    }

    // Anchors are island bodies; read the Island's color, since a shaded body is transparent.
    function anchor_color(found) {
        const island = found.item ? found.item.parent : null;
        return island && island.bg_color !== undefined ? island.bg_color : found.color;
    }

    // Whether the open popup is one the bar order reaches, so a walk key has somewhere to go. The picker is not, even when
    // it was opened from a bar popup (back_name), because Ctrl+J/K are its own row keys.
    function walkable() {
        if (root.open_name === "picker") return false;
        const order = root.order_on(root.open_screen_name, root.open_edge);
        return order.indexOf(root.open_name) !== -1 || (root.back_name !== "" && order.indexOf(root.back_name) !== -1);
    }

    // Steps to the next (delta 1) or previous (delta -1) module's popup in the open popup's bar's order, wrapping.
    function walk(delta) {
        const screen_name = root.open_screen_name;
        const order = root.order_on(screen_name, root.open_edge);
        if (order.length === 0) return;
        let idx = order.indexOf(root.open_name);
        if (idx === -1) {
            if (root.back_name === "") return;
            idx = order.indexOf(root.back_name);
            if (idx === -1) return;
        }
        const n = order.length;
        for (let step = 1; step <= n; step++) {
            const candidate = order[((idx + delta * step) % n + n) % n];
            const found = root.find_in_screen(screen_name, candidate);
            if (found) {
                root.open(candidate, found.item, root.anchor_color(found), screen_name, found.back_to);
                // A walk key means the keyboard is already on the popup, so the next one must hold it too, not wait for
                // Hyprland to hand focus over when the old layer unmaps.
                grab_keyboard = true;
                return;
            }
        }
    }

    // `swap`: a hover swap from the open popup (see swap_from, HoverPolicy.swap_source).
    // `keep_owner`: the caller is the HoverPopup that has just set hover_owner; any other open drops the owner.
    function open(name, anchor_item, color, screen_name, back_to, hands_off, swap, keep_owner) {
        let back = back_to || "";
        // A same-popup open emits no open_name change, so its hover owner has to be told (see keep_owner below).
        const reopened_owner = name === open_name ? root.hover_owner : null;
        root.swap_from = Policy.swap_source(!!swap && !!anchor_item, open_name, open_screen_name, name, screen_name || "");
        if (root.swap_from) root.measure_swap(root.swap_from.name);
        if (anchor_item) {
            open_anchor = anchor_item;
            open_color = color || Theme.bg_mantle;
            open_screen_name = screen_name || "";
        } else {
            const found = root.find_default(name);
            open_anchor = found ? found.item : null;
            open_color = found ? root.anchor_color(found) : (color || Theme.bg_mantle);
            // A popup with no module (the docked picker) opens on the screen it names.
            open_screen_name = found ? found.screen_name : (screen_name || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""));
            if (found && !back) back = found.back_to || "";
        }
        load_name = name;
        open_name = name;
        if (!keep_owner) root.hover_owner = null;
        // After open_name moves, so the warmed window of this popup finds itself wanted and stays mapped; another popup's unmaps.
        root.clear_warm();
        back_name = back;
        grab_keyboard = false;
        // After the grab reset above: pinning asks for the keyboard, which a plain open (IPC, no keyboard of its own) would otherwise lose.
        if (!keep_owner && reopened_owner) reopened_owner.pin();
        // After open_name moves, so a hands-off popup being replaced keeps its latched flag through its close animation.
        root.hands_off = !!hands_off;
    }

    // A feature that opens its popup its own way registers here by popup name (Screenshot: hands-off, with a submap).
    property var openers: ({})

    // Opens for a keybind or IPC call, where the pointer is not on the popup: asks for the keyboard up front, since a
    // popup replacing a keyboard-holding one (Settings) is otherwise never focused and its Ctrl+H/L Shortcuts stay dead.
    // Hover and click opens go through open() and keep the plain OnDemand focus.
    function open_with_keyboard(name) {
        if (root.openers[name]) return root.openers[name]();
        root.open(name, undefined);
        grab_keyboard = true;
    }

    // Opens on the named screen, never the focused one: anchored to that bar's module when it has one, else unanchored.
    // False when no such screen exists.
    function open_on(name, screen_name, hands_off) {
        if (!Quickshell.screens.some(s => s.name === screen_name)) return false;
        // An open popup only latches its screen as it opens, so moving it to another screen means closing and reopening.
        if (root.open_name === name && root.open_screen_name !== screen_name) {
            root.close();
            Qt.callLater(() => root.open_on(name, screen_name, hands_off));
            return true;
        }
        const found = root.find_in_screen(screen_name, name);
        if (found) {
            root.open(name, found.item, root.anchor_color(found), screen_name, found.back_to, hands_off);
            return true;
        }
        open_anchor = null;
        open_color = Theme.bg_mantle;
        open_screen_name = screen_name;
        root.swap_from = null;
        load_name = name;
        open_name = name;
        root.hover_owner = null;
        root.clear_warm();
        back_name = "";
        grab_keyboard = false;
        root.hands_off = !!hands_off;
        return true;
    }

    // Takes the keyboard back for the open popup on the focused monitor when it has lost it; false when there is nothing to do.
    function focus_open() {
        const focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        if (settled_name === "" || settled_name !== open_name || hands_off) return false;
        if (open_screen_name !== focused) return false;
        grab_keyboard = true;
        root.refuse_needless_grab();
        return grab_keyboard;
    }

    function mark_settled(name, settled) {
        if (settled) settled_name = name;
        else if (settled_name === name) settled_name = "";
    }

    function mark_closing(name, closing) {
        if (closing) closing_name = name;
        else if (closing_name === name) closing_name = "";
    }

    function close() {
        load_name = "";
        open_name = "";
        root.clear_warm();
        open_anchor = null;
        open_screen_name = "";
        back_name = "";
        // After open_name clears; see hover_owner.
        hover_owner = null;
        // After open_name clears, so the closing popup keeps ignoring input through its close animation.
        hands_off = false;
        grab_keyboard = false;
        // A popup closing mid-swap folds up as usual; the outgoing one already fading finishes on its own.
        swap_from = null;
    }

    // Closes the popup, then runs `fn` once Hyprland has unmapped its layer. Anything that opens a window from a popup
    // goes through here: a window that maps while the popup holds the keyboard is left unfocused, and the layer
    // closing then hands focus back to the window that had it before.
    function after_close(fn) {
        // A non-empty queue means the layer is still closing, so a second call waits too.
        if (root.open_name === "" && root.after_close_queue.length === 0) return fn();
        root.after_close_queue = root.after_close_queue.concat([fn]);
        root.close();
        after_close_fallback.restart();
    }

    // Every popup window shares the layer namespace, so a closelayer can also be the outgoing window of a swap or of a
    // popup reopened over its own fold. Then another popup holds the keyboard, and the queue waits for its close. A
    // hands-off or hover-opened popup holds no keyboard, so it never holds the queue.
    function layer_closed() {
        if (!root.holds_after_close) root.run_after_close_queue();
    }

    function run_after_close_queue() {
        after_close_fallback.stop();
        const queue = root.after_close_queue;
        root.after_close_queue = [];
        for (const fn of queue) fn();
    }

    // Reopens the popup that opened the current one, keeping the same anchor/color/screen.
    function back() {
        if (root.back_name === "") return;
        const found = root.find_in_screen(root.open_screen_name, root.back_name);
        root.open(root.back_name, root.open_anchor, root.open_color, root.open_screen_name, found ? found.back_to : "");
    }

    function toggle(name, anchor_item, color, screen_name) {
        if (open_name === name) close();
        else open(name, anchor_item, color, screen_name);
    }

    property var after_close_queue: []

    Connections {
        target: Hyprland
        enabled: root.after_close_queue.length > 0
        function onRawEvent(event) {
            if (event.name === "closelayer" && event.data === "quickshell-popup") root.layer_closed();
        }
    }

    // In case the closelayer event never arrives, the action still runs, just without the focus guarantee. It never
    // runs over a popup that holds the keyboard, which onHolds_after_closeChanged re-arms it for.
    Timer {
        id: after_close_fallback
        interval: 1000
        onTriggered: if (!root.holds_after_close) root.run_after_close_queue()
    }

    // Keybind workspace switches never touch the scrim, so close here too.
    Connections {
        target: Hyprland
        enabled: root.open_name !== ""
        function onRawEvent(event) {
            if (event.name === "workspacev2") root.close();
        }
    }
}
