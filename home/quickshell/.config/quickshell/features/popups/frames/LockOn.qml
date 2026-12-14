import QtQuick
import qs.core

// The bracket lock-on of a style with frame_lockon (Reticle), shared by the module popups and the floating which-key.
// lockon and lockon_content are 1 at rest, so a style without it, or a surface that is not eligible, never moves them.
// Interrupting always lands on that settled frame (finish), so the next start begins from a known state.
Item {
    id: root

    required property var st
    // The surface's own condition: a tooltip and a drawer (whose panel layers draw no brackets) are not eligible.
    property bool eligible: true
    // Scales every lockon_* timing of the style; at 0 nothing animates.
    property real anim_scale: 1

    property real lockon: 1
    property real lockon_content: 1
    readonly property bool running: lockon_anim.running

    // Off on battery too, where nothing animates (README, Development).
    readonly property bool gate: root.st.frame_lockon !== "" && root.eligible && root.anim_scale > 0 && PowerSource.on_ac

    // Content already on screen (a reopen during the closing fold) stays visible, so only the brackets replay.
    function start(content_on_screen: bool): void {
        if (!root.gate) return;
        lockon_anim.stop();
        root.lockon = 0;
        if (!content_on_screen) root.lockon_content = 0;
        lockon_anim.restart();
    }

    function finish(): void {
        lockon_anim.stop();
        root.lockon = 1;
        root.lockon_content = 1;
    }

    // Losing the gate mid lock-on (AC lost, a drawer appearing) ends it at the settled frame; regaining it never restarts it.
    onGateChanged: {
        if (!root.gate) root.finish();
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
