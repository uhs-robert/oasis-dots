import QtQuick

// One workspace of an AnimatedLook. The look states its `extent` along the bar, its gap included so the cell can grow
// from nothing, and its `body`, and draws from the progress values here. All are linear and rest at 0 or 1.
SwitchingCell {
    id: root

    readonly property bool leaving: root.look.is_leaving(root.ws_key)
    // Shown on a monitor that does not have the focus.
    readonly property bool shown: root.active && !root.focused

    // Which drawing to use. `count` is 0 as soon as the last window closes, and for every workspace that is going; this
    // waits until that window's icon is gone, and a workspace that goes before then keeps its occupied drawing.
    property bool empty: false

    // 0 to 1 as the workspace appears and back as it goes.
    readonly property alias present: present_progress.value
    property int present_ms: root.look.cell_ms
    // 0 to 1 since the focus came, and since it went. A new change lands the other, and both rest at 1.
    readonly property alias gained: gained_progress.value
    readonly property alias lost: lost_progress.value
    // 0 to 1 toward `raised` and back, for a state that turns round halfway. A look that keeps a shown workspace open
    // sets `raised` to `active`.
    property bool raised: root.focused
    readonly property alias lit: lit_progress.value

    // Gates the alert's loop, which belongs in a Loader. `attention` alone is its still form.
    readonly property bool alert_live: root.attention && !root.leaving && root.look.loops_live

    // A workspace on any monitor shows every window. Away from one it shows `cap` and a "+N".
    property int cap: 4
    readonly property bool capped: !root.focused && !root.active
    readonly property int extra: Math.max(0, root.count - root.cap)
    readonly property alias icon_keys: icon_keys

    // A window opened on a workspace that already stands.
    signal window_opened(string address)

    // The one order of the still states, so every look ranks them alike: the first of attention, special (`mark`),
    // focused, shown, hovered and empty that holds and that `colors` names, else `rest`. `mark` defaults to the host's
    // colour for a special workspace.
    function tone(colors) {
        if (root.attention && colors.attention !== undefined) return colors.attention;
        if (root.special) return colors.mark !== undefined ? colors.mark : root.mark;
        if (root.focused && colors.focused !== undefined) return colors.focused;
        if (root.shown && colors.shown !== undefined) return colors.shown;
        if (root.hovered && !root.focused && colors.hovered !== undefined) return colors.hovered;
        if (root.empty && colors.empty !== undefined) return colors.empty;
        return colors.rest;
    }

    // A click on a workspace that is going would create it again.
    enabled: !root.leaving

    onLeavingChanged: {
        present_progress.run(root.leaving ? 0 : 1, root.present_ms);
        // It may come back without its windows, after `emptied` has passed it over.
        if (!root.leaving && root.count === 0 && !emptied.running) root.empty = true;
    }
    onRaisedChanged: lit_progress.run(root.raised ? 1 : 0, root.raised ? root.look.lit_ms : root.look.unlit_ms)
    onFocusedChanged: {
        (root.focused ? lost_progress : gained_progress).land();
        (root.focused ? gained_progress : lost_progress).replay(root.focused ? root.look.gain_ms : root.look.loss_ms);
    }
    onCountChanged: {
        emptied.stop();
        if (root.count > 0) root.empty = false;
        else if (root.look.live) emptied.start();
        else root.empty = true;
    }
    Component.onCompleted: {
        root.empty = root.count === 0;
        lit_progress.value = root.raised ? 1 : 0;
        if (!root.look.live) return;
        // The windows it comes with are in already, so those that go while it is young can still animate.
        icon_keys.sync();
        icon_keys.live = true;
        present_progress.value = 0;
        present_progress.run(1, root.present_ms);
    }

    Timer {
        id: emptied
        interval: root.look.icon_out_ms
        onTriggered: if (!root.leaving) root.empty = true
    }

    Progress {
        id: present_progress
        live: root.look.live
    }

    Progress {
        id: gained_progress
        live: root.look.live
    }

    Progress {
        id: lost_progress
        live: root.look.live
    }

    Progress {
        id: lit_progress
        live: root.look.live
    }

    RetainedKeys {
        id: icon_keys
        keys: root.addresses
        leave_ms: root.look.on_screen ? root.look.icon_leave_ms : 0
        onAdded: key => {
            if (root.present === 1) root.window_opened(key);
        }
    }
}
