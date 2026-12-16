import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import "features/popups/frames"
import "ui/frames"
import "ui/frames/OpenEffects.js" as OpenEffects
import "ui/frames/PanelCuts.js" as Cuts
import "ui/frames/FrameOutline.js" as Outline

// Harness shell for run.py: plays the scenario named by $SCENARIO against the real features/popups/frames/LockOn.qml
// and the real ui/frames/OpenFx.qml host, in the same tree layout (run.py copies them in). The only effect it loads is
// the test-only ProbeFx.qml, through a registry row of its own that is never in the shipped OpenEffects.js.
// It samples the lock-on, the effect clock and the host at the times the scenario names, saves the samples to
// result.json under $XDG_STATE_HOME at the end, then quits.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("SCENARIO")
    property var samples: []

    // Style tokens as Reticle sets them, scaled to run fast: 400 ms brackets, 100 ms content delay, 200 ms content fade.
    QtObject {
        id: st
        property string open_effect: root.plan.open_effect === undefined ? "lockon" : root.plan.open_effect
        property int lockon_ms: 400
        property int lockon_content_delay: 100
        property int lockon_content_ms: 200
        // The colours the shipped effect items read, with Metroid's look.
        property color frame_color: "#070A0E"
        property color accent_color: "#7FA3C9"
        property color frame_border_color: "#4D7FA3C9"
        property color text_strong: "#E8FFE0"
        // SyncFx takes shade_2, or accent_color where shade_2 is clear.
        property color shade_2: "transparent"
        // AmberFx draws its line in key_fg.
        property color key_fg: "#f0e68c"
    }

    // The shipped rows plus two test-only kinds: one that plays in a drawer and one that does not.
    readonly property var registry: Object.assign({}, OpenEffects.rows, {
        probe: { file: "ProbeFx.qml", ms: 200, drawer: true },
        probe_flat: { file: "ProbeFx.qml", ms: 200, drawer: false },
        probe_open: { file: "ProbeFx.qml", ms: 200, drawer: true, at_open: true }
    })

    LockOn {
        id: lockon
        st: st
        registry: root.registry
        eligible: root.plan.eligible === undefined ? true : root.plan.eligible
        drawer: root.plan.drawer === true
        shown: root.plan.hidden !== true
        anim_scale: root.plan.anim_scale === undefined ? 1 : root.plan.anim_scale
    }

    // The frame's content layer, which an effect that reads the picture takes as its source.
    Rectangle {
        id: content_stub
        width: 354
        height: 500
        color: "#223344"
    }

    // For a plan with `with_source`: a content layer offset from the host so the crop has to map between them. The host
    // joins this tree then, since mapToItem needs one. Other plans keep the host unparented on `content_stub`.
    Item {
        id: stage
        Item {
            id: content
            x: 10
            y: 5
            width: 354
            height: 500
            Rectangle { anchors.fill: parent; color: "#223344" }
        }
    }

    // Wired as StyledFrame wires it.
    OpenFx {
        id: host
        parent: root.plan.with_source === true ? stage : null
        inset: root.plan.inset === undefined ? 0 : root.plan.inset
        st: st
        source_item: root.plan.with_source === true ? content : content_stub
        registry: root.registry
        progress: lockon.open_progress
        running: lockon.fx_running
        visible: lockon.shown
        border_width: 1
        // The frame's outline as StyledFrame builds it: `shape` is a FrameOutline.js shape, moved in by the host inset.
        frame_outline: root.plan.shape === undefined ? [] : Outline.area_outline(root.plan.shape, root.plan.inset === undefined ? 0 : root.plan.inset)
        // The effects that trace the edge or draw the border read these: the host sits 1 px inside the shape, as in StyledFrame.
        border_outline: root.plan.shape === undefined ? [] : Outline.area_outline(root.plan.shape, 0.5).map(p => [p[0] - 0.5, p[1] - 0.5])
        edge_outline: root.plan.shape === undefined ? [] : Outline.area_outline(root.plan.shape, 2).map(p => [p[0] + 1, p[1] + 1])
        rises: root.plan.rises === true
        width: 354
        height: 500
    }

    // Each plan: `actions` as [ms from start, name] (start, start_visible, finish, lose_ac, regain_ac, hide, show,
    // drawer_on) and `sample` times, `end` last. `open_effect` names the kind, `drawer` and `hidden` set the surface.
    readonly property var plans: ({
        // Runs on mains power: in its content delay at 80 ms, settled after the brackets and the content fade are done.
        runs: { actions: [[0, "start"]], sample: [80, 700], end: 750 },
        // Content already on screen keeps its opacity while the brackets replay.
        keeps_content: { actions: [[0, "start_visible"]], sample: [50], end: 100 },
        battery: { actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        scale_zero: { anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        ineligible: { eligible: false, actions: [[0, "start"]], sample: [100, 300], end: 350 },
        no_token: { open_effect: "", actions: [[0, "start"]], sample: [100, 300], end: 350 },
        // Losing mains power partway settles at once and the animation does not carry on.
        ac_lost: { actions: [[0, "start"], [100, "lose_ac"]], sample: [60, 150, 500], end: 550 },
        // Regaining mains power never restarts it.
        ac_regained: { actions: [[0, "start"], [100, "lose_ac"], [200, "regain_ac"]], sample: [150, 400], end: 450 },
        // hide_now, onClosed and a reopen during it all call finish.
        finish_mid: { actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // A restart after an interruption plays from the start again.
        restart: { actions: [[0, "start"], [100, "finish"], [200, "start"]], sample: [150, 250, 800], end: 850 },
        // A key press while the popup's accent line runs cancels the pending start.
        key_in_line: { actions: [[0, "begin_opening"], [50, "skip_opening"], [100, "start"]], sample: [150, 300], end: 350 },
        fx_key_in_line: { open_effect: "probe", actions: [[0, "begin_opening"], [50, "skip_opening"], [100, "start"]], sample: [150, 300], end: 350 },
        // The next opening plays again.
        key_then_reopen: { actions: [[0, "begin_opening"], [50, "skip_opening"], [100, "start"], [200, "begin_opening"], [250, "start"]], sample: [150, 300, 800], end: 850 },
        lockon_hidden: { hidden: true, actions: [[0, "start"]], sample: [100, 300], end: 350 },
        // Lock-on plays in a drawer too, on the same clock, and a start before the window is shown waits for it.
        lockon_drawer: { drawer: true, actions: [[0, "start"]], sample: [80, 700], end: 750 },
        lockon_drawer_pending: { drawer: true, hidden: true, actions: [[0, "start"], [50, "show"]], sample: [30, 150, 700], end: 750 },
        lockon_drawer_battery: { drawer: true, actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },

        // The host kinds, played by the test-only probe effect (200 ms). Rest means open_progress 1, no clock and no
        // effect item alive; lockon and lockon_content never move.
        fx_runs: { open_effect: "probe", actions: [[0, "start"]], sample: [20, 100, 450], end: 500 },
        fx_battery: { open_effect: "probe", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        fx_scale_zero: { open_effect: "probe", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        fx_hidden: { open_effect: "probe", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        fx_unknown: { open_effect: "nonesuch", actions: [[0, "start"]], sample: [50, 300], end: 350 },
        fx_ineligible: { open_effect: "probe", eligible: false, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        // Each way out (AC lost, hide, finish for close, hide_now, a key press or a reopen) settles at once.
        fx_ac_lost: { open_effect: "probe", actions: [[0, "start"], [100, "lose_ac"]], sample: [60, 150, 500], end: 550 },
        fx_ac_regained: { open_effect: "probe", actions: [[0, "start"], [100, "lose_ac"], [200, "regain_ac"]], sample: [150, 400], end: 450 },
        fx_hide_mid: { open_effect: "probe", actions: [[0, "start"], [100, "hide"]], sample: [60, 150, 500], end: 550 },
        fx_finish_mid: { open_effect: "probe", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        fx_restart: { open_effect: "probe", actions: [[0, "start"], [100, "finish"], [200, "start"]], sample: [150, 250, 800], end: 850 },
        // A start over a running effect replays it from zero.
        fx_reopen: { open_effect: "probe", actions: [[0, "start"], [100, "start"]], sample: [60, 150, 500], end: 550 },
        fx_drawer_ok: { open_effect: "probe", drawer: true, actions: [[0, "start"]], sample: [100, 450], end: 500 },
        fx_drawer_excluded: { open_effect: "probe_flat", drawer: true, actions: [[0, "start"]], sample: [100, 300], end: 350 },
        // A drawer appearing mid-play on a kind that does not draw in one settles it.
        // The shipped dither kind, with its threshold sampled early and half-way.
        dither_runs: { open_effect: "dither", actions: [[0, "start"]], sample: [20, 170, 450], end: 500 },
        dither_drawer: { open_effect: "dither", drawer: true, actions: [[0, "start"]], sample: [100, 450], end: 500 },
        dither_battery: { open_effect: "dither", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 450], end: 500 },
        dither_scale_zero: { open_effect: "dither", anim_scale: 0, actions: [[0, "start"]], sample: [100, 450], end: 500 },
        dither_hidden: { open_effect: "dither", hidden: true, actions: [[0, "start"]], sample: [100, 450], end: 500 },
        // A kind whose row says at_open ignores the late start and plays from start_open; a late kind ignores start_open.
        open_late_start: { open_effect: "probe_open", actions: [[0, "start"]], sample: [50, 300], end: 350 },
        open_start: { open_effect: "probe_open", actions: [[0, "start_open"]], sample: [100, 450], end: 500 },
        // A popup asks to start before its window is shown: the start waits for it, and a key press before cancels it.
        open_pending: { open_effect: "probe_open", hidden: true, actions: [[0, "start_open"], [50, "show"]], sample: [30, 150, 450], end: 500 },
        open_pending_key: { open_effect: "probe_open", hidden: true, actions: [[0, "start_open"], [20, "skip_opening"], [50, "show"]], sample: [100, 300], end: 350 },
        // The same wait for a late kind, as in a drawer whose accent line takes no time.
        open_pending_late: { open_effect: "probe", hidden: true, actions: [[0, "start"], [50, "show"]], sample: [30, 150, 450], end: 500 },
        late_start_open: { open_effect: "probe", actions: [[0, "start_open"]], sample: [50, 300], end: 350 },
        // The which-key has no accent line, so it plays whichever kind straight away.
        now_late: { open_effect: "probe", actions: [[0, "start_now"]], sample: [100, 450], end: 500 },
        now_open: { open_effect: "probe_open", actions: [[0, "start_now"]], sample: [100, 450], end: 500 },
        open_key: { open_effect: "probe_open", actions: [[0, "begin_opening"], [0, "start_open"], [50, "skip_opening"]], sample: [30, 150], end: 200 },
        // The shipped sweep kind (280 ms, after the line): plays, plays in a drawer, and obeys the same gates.
        sweep_runs: { open_effect: "sweep", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        sweep_drawer: { open_effect: "sweep", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        sweep_battery: { open_effect: "sweep", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        sweep_scale_zero: { open_effect: "sweep", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        sweep_hidden: { open_effect: "sweep", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        sweep_key: { open_effect: "sweep", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped wipe kind (280 ms, after the line): the same gates as the sweep.
        wipe_runs: { open_effect: "wipe", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        wipe_drawer: { open_effect: "wipe", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        wipe_battery: { open_effect: "wipe", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        wipe_scale_zero: { open_effect: "wipe", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        wipe_hidden: { open_effect: "wipe", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        wipe_key: { open_effect: "wipe", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped rows kind (280 ms, after the line): the same gates as the wipe.
        rows_runs: { open_effect: "rows", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        rows_drawer: { open_effect: "rows", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        rows_battery: { open_effect: "rows", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        rows_scale_zero: { open_effect: "rows", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        rows_hidden: { open_effect: "rows", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        rows_key: { open_effect: "rows", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped motes kind (280 ms, after the line): the same gates again.
        motes_runs: { open_effect: "motes", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        motes_drawer: { open_effect: "motes", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        motes_battery: { open_effect: "motes", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        motes_scale_zero: { open_effect: "motes", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        motes_hidden: { open_effect: "motes", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        motes_key: { open_effect: "motes", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped mosaic kind (280 ms, after the line): the same gates again.
        mosaic_runs: { open_effect: "mosaic", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        mosaic_drawer: { open_effect: "mosaic", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        mosaic_battery: { open_effect: "mosaic", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        mosaic_scale_zero: { open_effect: "mosaic", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        mosaic_hidden: { open_effect: "mosaic", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        mosaic_key: { open_effect: "mosaic", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped band kind (280 ms, after the line): the same gates again.
        band_runs: { open_effect: "band", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        band_drawer: { open_effect: "band", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        band_battery: { open_effect: "band", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        band_scale_zero: { open_effect: "band", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        band_hidden: { open_effect: "band", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        band_key: { open_effect: "band", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped sync kind (300 ms, after the line): the same gates again.
        sync_runs: { open_effect: "sync", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        sync_drawer: { open_effect: "sync", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        sync_battery: { open_effect: "sync", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        sync_scale_zero: { open_effect: "sync", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        sync_hidden: { open_effect: "sync", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        sync_key: { open_effect: "sync", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped settle kind (280 ms, after the line): the same gates again.
        settle_runs: { open_effect: "settle", with_source: true, inset: 12, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        settle_drawer: { open_effect: "settle", with_source: true, inset: 12, drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        settle_battery: { open_effect: "settle", with_source: true, inset: 12, actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        settle_scale_zero: { open_effect: "settle", with_source: true, inset: 12, anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        settle_hidden: { open_effect: "settle", with_source: true, inset: 12, hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        settle_key: { open_effect: "settle", with_source: true, inset: 12, actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped float kind (280 ms, after the line): the same gates again.
        float_runs: { open_effect: "float", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        float_drawer: { open_effect: "float", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        float_battery: { open_effect: "float", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        float_scale_zero: { open_effect: "float", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        float_hidden: { open_effect: "float", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        float_key: { open_effect: "float", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped vector kind (300 ms, after the line): the same gates again.
        vector_runs: { open_effect: "vector", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        vector_drawer: { open_effect: "vector", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        vector_battery: { open_effect: "vector", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        vector_scale_zero: { open_effect: "vector", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        vector_hidden: { open_effect: "vector", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        vector_key: { open_effect: "vector", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The octagon path: a cut, square bar-side corners, a rising panel and an inset deeper than the cut.
        // A deep inset flattens the area outline to a box, which the edge trace must not follow.
        vector_cut: { open_effect: "vector", inset: 12, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 6, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        vector_cut_flat: { open_effect: "vector", shape: { kind: "octagon", w: 354, h: 500, cut: 12, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        // The shipped scan kind (280 ms, after the line): the same gates again.
        scan_runs: { open_effect: "scan", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        scan_drawer: { open_effect: "scan", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        scan_battery: { open_effect: "scan", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        scan_scale_zero: { open_effect: "scan", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        scan_hidden: { open_effect: "scan", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        // A chamfered drawer: the host hands the effect the drawer body's outline, or the cover masks to a plain box over the chamfer tips.
        scan_drawer_cut: { open_effect: "scan", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "chamfer", step: 0, cut: 12 }, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        scan_key: { open_effect: "scan", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped shimmer kind (280 ms, after the line): the same gates again.
        shimmer_runs: { open_effect: "shimmer", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        shimmer_drawer: { open_effect: "shimmer", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        shimmer_battery: { open_effect: "shimmer", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        shimmer_scale_zero: { open_effect: "shimmer", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        shimmer_hidden: { open_effect: "shimmer", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        shimmer_key: { open_effect: "shimmer", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // The shipped print kind (290 ms, after the line): the same gates again.
        print_runs: { open_effect: "print", actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        print_drawer: { open_effect: "print", drawer: true, actions: [[0, "start"]], sample: [140, 450], end: 500 },
        print_battery: { open_effect: "print", actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        print_scale_zero: { open_effect: "print", anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        print_hidden: { open_effect: "print", hidden: true, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        print_key: { open_effect: "print", actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // A cut and a slant frame: the host hands each moved effect the frame's outline, which CornerMask masks to. The
        // octagon keeps its top corners square (a bar above) and rises; the slant sits under a deeper inset.
        sweep_cut: { open_effect: "sweep", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        sweep_slant: { open_effect: "sweep", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        wipe_cut: { open_effect: "wipe", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        wipe_slant: { open_effect: "wipe", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        rows_cut: { open_effect: "rows", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        rows_slant: { open_effect: "rows", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        motes_cut: { open_effect: "motes", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        motes_slant: { open_effect: "motes", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        mosaic_cut: { open_effect: "mosaic", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        mosaic_slant: { open_effect: "mosaic", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        band_cut: { open_effect: "band", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        band_slant: { open_effect: "band", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        scan_cut: { open_effect: "scan", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        scan_slant: { open_effect: "scan", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        print_cut: { open_effect: "print", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        print_slant: { open_effect: "print", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        // Shimmer, vector and float under a cut, a slant and a round or pixel drawer: each masks its cover or glow to the frame outline.
        shimmer_cut: { open_effect: "shimmer", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        shimmer_slant: { open_effect: "shimmer", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        shimmer_drawer_round: { open_effect: "shimmer", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "round", step: 0, cut: 14 }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        shimmer_drawer_pixel: { open_effect: "shimmer", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "pixel", step: 3, cut: 14 }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        vector_octagon: { open_effect: "vector", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        vector_slant: { open_effect: "vector", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        vector_drawer_round: { open_effect: "vector", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "round", step: 0, cut: 14 }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        vector_drawer_pixel: { open_effect: "vector", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "pixel", step: 3, cut: 14 }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        float_cut: { open_effect: "float", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: true, top_right: true, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        float_slant: { open_effect: "float", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        float_drawer_round: { open_effect: "float", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "round", step: 0, cut: 14 }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        float_drawer_pixel: { open_effect: "float", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "pixel", step: 3, cut: 14 }, actions: [[0, "start"]], sample: [20, 140, 450], end: 500 },
        fx_drawer_appears: { open_effect: "probe_flat", actions: [[0, "start"], [100, "drawer_on"]], sample: [60, 150, 500], end: 550 }
    })
    readonly property var plan: root.plans[root.scenario]

    // The x and width of each named item under `item`, for a check that reads an effect's real geometry.
    function named_geometry(item, names) {
        const found = {};
        const walk = node => {
            if (!node) return;
            if (names.indexOf(node.objectName) >= 0) found[node.objectName] = [node.x, node.width];
            for (const child of node.children) walk(child);
        };
        walk(item);
        return found;
    }

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    Instantiator {
        model: root.plan.actions
        delegate: Timer {
            required property var modelData
            interval: modelData[0]
            running: true
            onTriggered: {
                const name = modelData[1];
                if (name === "start") lockon.start(false);
                else if (name === "start_open") lockon.start_open(false);
                else if (name === "start_now") lockon.start_now(false);
                else if (name === "start_visible") { lockon.lockon_content = 0.7; lockon.start(true); }
                else if (name === "finish") lockon.finish();
                else if (name === "lose_ac") PowerSource.on_ac = false;
                else if (name === "regain_ac") PowerSource.on_ac = true;
                else if (name === "begin_opening") lockon.begin_opening();
                else if (name === "skip_opening") lockon.skip_opening();
                else if (name === "hide") lockon.shown = false;
                else if (name === "show") lockon.shown = true;
                else if (name === "drawer_on") lockon.drawer = true;
            }
        }
    }

    Instantiator {
        model: root.plan.sample
        delegate: Timer {
            required property var modelData
            interval: modelData
            running: true
            onTriggered: root.samples = root.samples.concat([{ t: modelData, lockon: lockon.lockon, content: lockon.lockon_content, running: lockon.running, open: lockon.open_progress, fx_running: lockon.fx_running, host_active: host.active, item: host.item !== null, item_progress: host.item ? host.item.progress : -1, item_st: host.item ? host.item.st === st : false, item_cut: host.item && host.item.cut !== undefined ? host.item.cut : -99, item_edge: host.item && host.item.edge_outline !== undefined ? host.item.edge_outline.length : -1, item_border: host.item && host.item.border_outline !== undefined ? host.item.border_outline.length : -1, item_outline: host.item && host.item.frame_outline !== undefined ? host.item.frame_outline.length : -1, scan: root.named_geometry(host.item, ["scan_glow", "scan_edge"]), level: host.item && host.item.level !== undefined ? host.item.level : -1, crop: host.item && host.item.crop !== undefined ? [host.item.crop.x, host.item.crop.y, host.item.crop.width, host.item.crop.height] : null }])
        }
    }

    Timer {
        interval: root.plan.end
        running: true
        onTriggered: result_file.setText(JSON.stringify(root.samples))
    }
}
