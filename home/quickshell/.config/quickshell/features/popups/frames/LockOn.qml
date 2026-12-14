import QtQuick
import qs.core
import "../../../ui/frames/OpenEffects.js" as OpenEffects

// The open effect of a style (open_effect), shared by the module popups and the floating which-key, and the one gate
// for every kind: never on battery, with anim_scale 0, while the surface is hidden or not eligible.
// The "lockon" kind is the bracket lock-on: lockon and lockon_content are 1 at rest, so a style without it never moves them.
// Every other kind drives open_progress (1 at rest) for the host in StyledFrame (OpenFx). Interrupting always lands on
// the settled frame (finish), so the next start begins from a known state.
Item {
    id: root

    required property var st
    // The surface's own condition: a tooltip is not eligible.
    property bool eligible: true
    // A frame drawer plays only the kinds whose registry row says drawer: lock-on draws brackets its panel layers lack.
    property bool drawer: false
    // The surface is mapped. A hidden surface never starts an effect and one that hides mid-play settles.
    property bool shown: true
    // Scales every timing of the effect; at 0 nothing animates.
    property real anim_scale: 1
    // The kinds this gate knows; a test shell adds a row of its own.
    property var registry: OpenEffects.rows

    readonly property string kind: root.st.open_effect
    property real lockon: 1
    property real lockon_content: 1
    property real open_progress: 1
    readonly property bool fx_running: fx_anim.running
    readonly property bool running: lockon_anim.running || fx_anim.running

    // Off on battery too, where nothing animates (README, Development).
    readonly property bool gate: root.kind !== "" && OpenEffects.known(root.kind, root.registry) && root.eligible && (!root.drawer || OpenEffects.drawer_ok(root.kind, root.registry)) && root.shown && root.anim_scale > 0 && PowerSource.on_ac

    // A surface that starts the effect later than it opens (the popup's accent line runs first) calls begin_opening when
    // the opening starts. A key press in that gap calls skip_opening: it settles now and the pending start does nothing.
    property bool skip_start: false
    function begin_opening(): void {
        root.skip_start = false;
    }
    function skip_opening(): void {
        root.finish();
        root.skip_start = true;
    }

    // A surface with an accent line calls start once the line is done, for the kinds that wait for it, and start_open
    // at the opening itself, for the kinds whose row says at_open. A surface with no line calls start_now.
    function start(content_on_screen: bool): void {
        if (OpenEffects.at_open(root.kind, root.registry)) return;
        root.start_now(content_on_screen);
    }

    function start_open(content_on_screen: bool): void {
        if (!OpenEffects.at_open(root.kind, root.registry)) return;
        root.start_now(content_on_screen);
    }

    // Content already on screen (a reopen during the closing fold) stays visible, so only the brackets replay.
    // A popup asks in the same step that makes it visible, and in a drawer the accent line takes no time, so the window
    // may not report shown yet: such a start waits for shown (onShownChanged) instead of being refused by the gate.
    property bool open_pending: false
    property bool pending_content: false
    function start_now(content_on_screen: bool): void {
        if (!root.shown && root.kind !== "" && root.eligible && !root.skip_start) {
            root.open_pending = true;
            root.pending_content = content_on_screen;
            return;
        }
        if (!root.gate || root.skip_start) return;
        if (root.kind === "lockon") {
            lockon_anim.stop();
            root.lockon = 0;
            if (!content_on_screen) root.lockon_content = 0;
            lockon_anim.restart();
        } else {
            fx_anim.stop();
            root.open_progress = 0;
            fx_anim.restart();
        }
    }

    function finish(): void {
        root.open_pending = false;
        lockon_anim.stop();
        root.lockon = 1;
        root.lockon_content = 1;
        fx_anim.stop();
        root.open_progress = 1;
    }

    // Losing the gate mid-play (AC lost, a drawer appearing, the surface hiding) ends it at the settled frame; regaining it never restarts it.
    onGateChanged: {
        if (!root.gate) root.finish();
    }

    onShownChanged: {
        if (!root.shown) root.finish();
        else if (root.open_pending) Qt.callLater(root.start_pending);
    }

    // Deferred a turn: the gate is a binding on shown, and this handler can run before it has been re-evaluated.
    function start_pending(): void {
        if (!root.open_pending) return;
        root.open_pending = false;
        root.start_now(root.pending_content);
    }

    NumberAnimation {
        id: fx_anim
        target: root
        property: "open_progress"
        from: 0
        to: 1
        duration: OpenEffects.ms_of(root.kind, root.st, root.registry) * root.anim_scale
    }

    SequentialAnimation {
        id: lockon_anim
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "lockon"
                to: 1
                duration: root.st.lockon_ms * root.anim_scale
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.2, 0.7, 0.1, 1, 1, 1]
            }
            SequentialAnimation {
                PauseAnimation { duration: root.st.lockon_content_delay * root.anim_scale }
                NumberAnimation { target: root; property: "lockon_content"; to: 1; duration: root.st.lockon_content_ms * root.anim_scale; easing.type: Easing.OutCubic }
            }
        }
    }
}
