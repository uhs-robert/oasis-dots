import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs.core
import qs.features.bar
import qs.theme
import qs.features.popups
import qs.ui.frames
import "ToastExtent.js" as ToastExtent

PanelWindow {
    id: root

    // The screen focused when the stack last opened; with the screen frame on it stays through the show, so a focus
    // change never moves a drawer that is on screen (same pattern as Osd). Floating cards follow the focused screen.
    // Keyed on the global setting, not `drawer`, which is derived from the screen.
    property string held_screen_name: ""
    readonly property var focused_screen: {
        const mon = Hyprland.focusedMonitor;
        return mon ? Quickshell.screens.find(s => s.name === mon.name) || null : null;
    }
    screen: Style.screen_frame_on ? Quickshell.screens.find(s => s.name === root.held_screen_name) || null : root.focused_screen

    readonly property var visible_toasts: NotificationState.visible_toasts
    readonly property bool wanted: root.visible_toasts.length > 0
    visible: root.wanted || root.extent > 0 || root.places.length > 0 || empty_frame.running

    function hold_screen() {
        const mon = Hyprland.focusedMonitor;
        root.held_screen_name = mon ? mon.name : "";
    }

    // onWantedChanged does not fire for toasts already present at load.
    Component.onCompleted: {
        if (root.wanted) root.hold_screen();
        root.update_places();
    }

    // The held screen is stale (or empty) if the frame was off when the stack opened.
    Connections {
        target: Style
        function onScreen_frame_onChanged() {
            if (Style.screen_frame_on && root.wanted) root.hold_screen();
        }
    }

    // Only a fully folded window picks up the focused screen; a toast arriving mid-fold stays where it is.
    onWantedChanged: if (root.wanted && root.extent <= 0) root.hold_screen()

    // With the screen frame on, the stack is one drawer at the top right that grows and shrinks with the cards;
    // without one, floating cards each play the style's own arrival.
    readonly property var screen_frame: root.screen ? ScreenFrames.layout_for(root.screen) : null
    readonly property bool drawer: scaffold.active
    readonly property real screen_width: root.screen ? root.screen.width : 1920
    readonly property real screen_height: root.screen ? root.screen.height : 1080
    readonly property real card_width: 400
    // The window is as deep as a full stack could be, so it never resizes while the shape grows inside it.
    readonly property real window_depth: ToastExtent.window_depth((scaffold.hole ? scaffold.hole.h : root.screen_height) - 2 * (scaffold.cover + scaffold.fillet))

    // How deep the drawer is drawn, easing toward the stack's height (0 when nothing is shown). A Behavior retargets from
    // wherever it is, so a card added or removed, or a toast arriving mid-fold, never restarts or jumps it.
    readonly property real target: root.drawer && root.wanted ? root.stack_height : 0
    property real stack_height: 0
    property real extent: root.target
    property bool snapping: false

    Behavior on extent {
        enabled: !root.snapping
        NumberAnimation {
            id: extent_move
            duration: ToastExtent.duration(root.target, root.extent)
            easing.type: ToastExtent.opening(root.target, root.extent) ? Easing.OutCubic : Easing.InCubic
            // A folded window must not hold the keyboard.
            onRunningChanged: if (!extent_move.running && !root.wanted && root.extent <= 0) NotificationState.leave_toast_focus()
        }
    }

    // Cards slide under a still cursor while the drawer moves, so card hover is not acted on until it settles.
    readonly property bool moving: root.drawer && Math.abs(root.extent - root.target) > 0.5

    // A switch of frame or of bar edge while shown restarts from closed instead of sliding across.
    readonly property string bar_edge: root.screen_frame ? root.screen_frame.edge : ""
    onDrawerChanged: root.reset_extent()
    onBar_edgeChanged: root.reset_extent()

    function reset_extent() {
        // No stop() on extent_move: Qt refuses to stop a Behavior's animation. The rebind below writes through the Behavior, which ends it.
        root.snapping = true;
        root.extent = 0;
        root.snapping = false;
        root.extent = Qt.binding(() => root.target);
    }

    // The style's motion for floating cards, or "" for cards that arrive by themselves, fade out and jump into place.
    readonly property string motion: !root.drawer && PowerSource.on_ac && ToastExtent.MOTIONS[Style.toast_enter] ? Style.toast_enter : ""
    // See ToastExtent.next_places.
    property var places: []
    property int last_key: 0
    property bool updating: false
    // A leaving card's place is closing, which moves the cards under it without a slide of their own.
    property bool folding: false

    // A style switch, a frame or a pulled plug mid-motion: leaving cards go at once and the rest settle (the card's own
    // onMotionChanged).
    onMotionChanged: {
        root.places = root.places.filter(place => !place.leaving);
        root.update_places();
    }

    function update_places() {
        const known = root.places.map(place => place.key);
        root.updating = true;
        root.places = ToastExtent.next_places(root.places, root.visible_toasts, root.motion !== "", () => ++root.last_key);
        root.updating = false;
        root.stack_cards(true);
        if (root.motion === "") return;
        root.places.forEach((place, i) => {
            if (known.includes(place.key)) return;
            const pushes = root.places.slice(i + 1).some(under => known.includes(under.key));
            const card = root.card_for(place.key);
            if (card) card.arrive(pushes ? ToastExtent.MOTIONS[root.motion].wait : 0);
        });
    }

    function card_for(key) {
        for (let i = 0; i < cards.count; i++) {
            const card = cards.itemAt(i);
            if (card && card.modelData === key) return card;
        }
        return null;
    }

    // Puts every card under the one before it. The cards place themselves rather than sit in a layout, which would move
    // them in one frame. `slides` is false where they ride on another card's own motion.
    function stack_cards(slides) {
        if (root.updating) return;
        root.folding = root.places.some(place => {
            const card = root.card_for(place.key);
            return card !== null && card.folded > 0;
        });
        let y = 0;
        for (const place of root.places) {
            const card = root.card_for(place.key);
            if (!card) continue;
            card.move_to(y, slides);
            y += card.room;
        }
        column.implicitHeight = Math.max(0, y - ToastExtent.SPACING);
    }

    function card_gone(key) {
        if (!root.places.some(place => place.key === key)) return;
        // Started first: the window unmaps as soon as nothing below holds it.
        if (root.places.length === 1) empty_frame.restart();
        root.places = root.places.filter(place => place.key !== key);
        root.stack_cards(true);
    }

    // Hyprland fades a closing layer's last picture, so an emptied window stays for a frame that draws nothing.
    Timer {
        id: empty_frame
        interval: 34
    }

    function measure_stack() {
        root.stack_height = ToastExtent.stack_height(column.implicitHeight + ToastExtent.PAD * 2, root.visible_toasts.length, root.stack_height, root.window_depth);
    }
    onVisible_toastsChanged: {
        root.update_places();
        root.measure_stack();
    }

    WlrLayershell.namespace: "quickshell-toast"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: NotificationState.toast_focus && root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: NotificationState
        function onToast_focusChanged() {
            if (NotificationState.toast_focus) column.forceActiveFocus();
        }
    }

    Connections {
        target: Popups
        function onOpen_nameChanged() {
            if (Popups.open_name !== "") NotificationState.leave_toast_focus();
        }
    }

    function handle_key(event) {
        const shift = event.modifiers & Qt.ShiftModifier;
        if (event.key === Qt.Key_J) NotificationState.move_toast(1);
        else if (event.key === Qt.Key_K) NotificationState.move_toast(-1);
        else if (event.key === Qt.Key_L) NotificationState.move_toast_action(shift ? 99 : 1);
        else if (event.key === Qt.Key_H) NotificationState.move_toast_action(shift ? -99 : -1);
        else if (event.key === Qt.Key_0) NotificationState.move_toast_action(-99);
        else if (event.text === "$") NotificationState.move_toast_action(99);
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) NotificationState.invoke_selected_toast();
        else if (event.key === Qt.Key_D || event.key === Qt.Key_X) NotificationState.dismiss_selected_toast();
        else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && !shift) NotificationState.invoke_toast_action_at(event.key - Qt.Key_0);
        else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) NotificationState.leave_toast_focus();
        else return;
        event.accepted = true;
    }

    color: "transparent"
    // No explicit exclusiveZone on a drawer: even 0 overrides Ignore, so the frame's zones would push it inward. A
    // floating stack takes the zone 0 default, and a top bar's zone already pushes it below the bar.
    exclusionMode: root.drawer ? ExclusionMode.Ignore : ExclusionMode.Normal

    anchors.top: true
    anchors.right: true
    margins.top: root.drawer ? scaffold.place.margin_top : 8
    margins.right: root.drawer ? scaffold.place.margin_right : 8 - root.edge_room

    // Moving cards come from the screen edge and out of a stack that is already shorter, so their window reaches the
    // edge and is as deep as a full stack from the start.
    readonly property real edge_room: root.motion !== "" ? 8 : 0
    implicitWidth: root.drawer ? scaffold.full.surface.width : root.card_width + root.edge_room
    implicitHeight: root.drawer ? scaffold.full.surface.height : root.motion !== "" ? Math.max(root.window_depth, column.implicitHeight) : column.implicitHeight

    // Live input, unlike the other drawers: clicks and hover reach the cards over the body, and the transparent rest of
    // the window (fillet corners, the unfilled depth) passes them through.
    mask: root.motion !== "" ? cards_input : stack_input

    // Each card's own Region; a leaving card takes no clicks, so neither does its place.
    Region {
        id: cards_input
    }

    Region {
        id: stack_input
        x: root.drawer ? body_clip.x : column.x
        y: root.drawer ? body_clip.y : column.y
        width: root.drawer ? body_clip.width : column.width
        height: root.drawer ? body_clip.height : column.height
    }

    DrawerWindowPublisher {
        screen_name: root.screen ? root.screen.name : ""
        rect: scaffold.window_rect
    }

    TransientDrawer {
        id: scaffold
        screen_frame: root.screen_frame
        screen_name: root.screen ? root.screen.name : ""
        screen_width: root.screen_width
        screen_height: root.screen_height
        side: "right"
        panel_width: root.card_width
        panel_height: root.window_depth
        shown: root.visible
        window_width: root.width
        extent: root.extent
    }

    // The body uncovers the cards as it grows; floating, this is the stack itself and clips nothing.
    Item {
        id: body_clip
        x: root.drawer ? scaffold.body.x : 0
        y: root.drawer ? scaffold.body.y : 0
        width: root.drawer ? scaffold.body.width : root.width
        height: root.drawer ? scaffold.body.height : root.height
        clip: root.drawer

        Item {
            id: column
            x: root.drawer ? ToastExtent.PAD : 0
            y: root.drawer ? ToastExtent.PAD : 0
            width: root.drawer ? parent.width - ToastExtent.PAD * 2 : root.card_width
            height: implicitHeight
            focus: true

            onImplicitHeightChanged: root.measure_stack()
            Keys.onPressed: event => root.handle_key(event)

            Repeater {
                id: cards
                // Keys, not places: a model snapshots copies of its objects. ScriptModel keeps the surviving cards alive.
                model: ScriptModel {
                    values: root.places.map(place => place.key)
                }
                onItemAdded: (index, card) => cards_input.regions.push(card.click_region)

                NotificationToastCard {
                    id: toast_card
                    required property var modelData
                    required property int index
                    readonly property var place: root.places.find(place => place.key === toast_card.modelData) || null
                    full_width: column.width
                    entry: toast_card.place ? toast_card.place.entry : null
                    leaving: toast_card.place !== null && toast_card.place.leaving
                    motion: root.motion
                    on_screen: root.backingWindowVisible
                    in_drawer: root.drawer
                    moving: root.moving || root.folding || toast_card.sliding
                    selected: NotificationState.toast_focus && !toast_card.leaving && toast_card.entry !== null && toast_card.entry.id === NotificationState.toast_selected_id
                    focused_action: toast_card.selected ? NotificationState.toast_action : -1
                    onRoomChanged: root.stack_cards(toast_card.due)
                    onGone: root.card_gone(toast_card.modelData)
                }
            }
        }
    }
}
