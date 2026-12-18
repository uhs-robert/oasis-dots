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
// It plays the scenario's steps in order through Sequencer.qml, samples the lock-on, the effect clock and the host where
// a step says, saves the samples to result.json under $XDG_STATE_HOME after the last step, then quits.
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

    // Each plan: the surface (`open_effect` names the kind, `drawer`, `hidden`, `eligible`, `anim_scale`, and for the
    // host `with_source`, `inset`, `shape`, `rises`) and its Sequencer `steps`. Actions are in act(), conditions in
    // check(). A sample is taken where its state is waited for: by the effect's progress, not by the clock, so a stall
    // cannot put it in the wrong phase. A case where nothing may play waits a minimum before each sample instead.
    // How long a full run may take: the kind's own ms (OpenEffects.ms_of, or the brackets for lock-on) and 50 ms, about
    // three frames, for the frame that ends it. A `deadline` step right after the start holds the run to it whatever the load (see
    // Sequencer.qml); an effect that runs slower than its row says misses it.
    readonly property real nominal_ms: (st.open_effect === "lockon" ? st.lockon_ms : OpenEffects.ms_of(st.open_effect, st, root.registry)) * lockon.anim_scale
    readonly property real run_limit_ms: root.nominal_ms + 50
    // `past` ends a wait for a window that the run went past, so a stall that skips it reads as such.
    readonly property var fx_run_steps: [["start"], ["deadline", "rest", "run"], ["until", "covered"], ["sample", "early"], ["until", "mid", null, "rest"], ["sample", "mid"], ["until", "rest"], ["sample", "rest"]]
    // Lock-on's content delay is judged from when the content first rose (content_rises), not from a sample.
    readonly property var lockon_run_steps: [["start"], ["deadline", "rest", "run"], ["until", "moving", null, "rest"], ["sample", "delay"], ["until", "rest"], ["sample", "end"]]
    readonly property var dither_run_steps: root.fx_run_steps
    readonly property var regained_steps: [["start"], ["until", "moving"], ["lose_ac"], ["wait", 50], ["sample", "first"], ["wait", 50], ["regain_ac"], ["wait", 200], ["sample", "second"]]
    readonly property var key_in_line_steps: [["begin_opening"], ["wait", 50], ["skip_opening"], ["wait", 50], ["start"], ["wait", 50], ["sample", "first"], ["wait", 150], ["sample", "second"]]
    // An interruption mid-play: sampled playing, interrupted in the same step, sampled at once and again once the
    // whole effect would have run.
    function out_steps(action) {
        return [["start"], ["until", "moving"], ["sample", "playing"], [action], ["sample", "after"], ["wait", 400], ["sample", "later"]];
    }
    // Nothing may play: samples at least first and second ms after the start.
    function gated(action, first, second) {
        return [[action], ["wait", first], ["sample", "first"], ["wait", second - first], ["sample", "second"]];
    }
    // The same on battery, the start 50 ms after mains power goes; first and second count from the power loss.
    function on_battery(first, second) {
        return [["lose_ac"], ["wait", 50]].concat(root.gated("start", first - 50, second - 50));
    }
    function plays_steps(action) {
        return [[action], ["deadline", "rest", "run"], ["until", "moving", null, "rest"], ["sample", "playing"], ["until", "rest"], ["sample", "rest"]];
    }
    // A start before the surface is shown waits for it.
    function pending_steps(action) {
        return [[action], ["wait", 30], ["sample", "hidden"], ["wait", 20], ["show"], ["until", "moving"], ["deadline", "rest", "run"], ["sample", "shown"], ["until", "rest"], ["sample", "end"]];
    }

    readonly property var plans: ({
        // Runs on mains power: content still hidden in its delay, settled after the brackets and the content fade are done.
        runs: { steps: root.lockon_run_steps },
        // Content already on screen keeps its opacity while the brackets replay.
        keeps_content: { steps: [["start_visible"], ["until", "moving"], ["sample", "playing"]] },
        battery: { steps: root.on_battery(100, 300) },
        scale_zero: { anim_scale: 0, steps: root.gated("start", 50, 300) },
        ineligible: { eligible: false, steps: root.gated("start", 100, 300) },
        no_token: { open_effect: "", steps: root.gated("start", 100, 300) },
        // Losing mains power partway settles at once and the animation does not carry on.
        ac_lost: { steps: root.out_steps("lose_ac") },
        // Regaining mains power never restarts it.
        ac_regained: { steps: root.regained_steps },
        // hide_now, onClosed and a reopen during it all call finish.
        finish_mid: { steps: root.out_steps("finish") },
        // A restart after an interruption plays from the start again.
        restart: { steps: [["start"], ["until", "moving"], ["finish"], ["sample", "interrupted"], ["wait", 100], ["start"], ["deadline", "rest", "run"], ["until", "moving", null, "rest"], ["sample", "replay"], ["until", "rest"], ["sample", "end"]] },
        // A key press while the popup's accent line runs cancels the pending start.
        key_in_line: { steps: root.key_in_line_steps },
        fx_key_in_line: { open_effect: "probe", steps: root.key_in_line_steps },
        // The next opening plays again.
        key_then_reopen: { steps: [["begin_opening"], ["wait", 50], ["skip_opening"], ["wait", 50], ["start"], ["wait", 50], ["sample", "after_key"], ["wait", 50], ["begin_opening"], ["wait", 50], ["start"], ["deadline", "rest", "run"], ["until", "moving", null, "rest"], ["sample", "reopened"], ["until", "rest"], ["sample", "end"]] },
        lockon_hidden: { hidden: true, steps: root.gated("start", 100, 300) },
        // Lock-on plays in a drawer too, on the same clock, and a start before the window is shown waits for it.
        lockon_drawer: { drawer: true, steps: root.lockon_run_steps },
        lockon_drawer_pending: { drawer: true, hidden: true, steps: root.pending_steps("start") },
        lockon_drawer_battery: { drawer: true, steps: root.on_battery(100, 300) },

        // The host kinds, played by the test-only probe effect (200 ms). Rest means open_progress 1, no clock and no
        // effect item alive; lockon and lockon_content never move.
        fx_runs: { open_effect: "probe", steps: root.fx_run_steps },
        fx_battery: { open_effect: "probe", steps: root.on_battery(100, 300) },
        fx_scale_zero: { open_effect: "probe", anim_scale: 0, steps: root.gated("start", 50, 300) },
        fx_hidden: { open_effect: "probe", hidden: true, steps: root.gated("start", 50, 300) },
        fx_unknown: { open_effect: "nonesuch", steps: root.gated("start", 50, 300) },
        fx_ineligible: { open_effect: "probe", eligible: false, steps: root.gated("start", 50, 300) },
        // Each way out (AC lost, hide, finish for close, hide_now, a key press or a reopen) settles at once.
        fx_ac_lost: { open_effect: "probe", steps: root.out_steps("lose_ac") },
        fx_ac_regained: { open_effect: "probe", steps: root.regained_steps },
        fx_hide_mid: { open_effect: "probe", steps: root.out_steps("hide") },
        fx_finish_mid: { open_effect: "probe", steps: root.out_steps("finish") },
        fx_restart: { open_effect: "probe", steps: [["start"], ["until", "moving"], ["finish"], ["sample", "interrupted"], ["wait", 100], ["start"], ["deadline", "rest", "run"], ["until", "moving", null, "rest"], ["sample", "replay"], ["until", "rest"], ["sample", "end"]] },
        // A start over a running effect replays it from zero.
        fx_reopen: { open_effect: "probe", steps: [["start"], ["until", "past_third", null, "rest"], ["sample", "first"], ["start"], ["deadline", "rest", "run"], ["sample", "replayed"], ["until", "rest"], ["sample", "rest"]] },
        fx_drawer_ok: { open_effect: "probe", drawer: true, steps: root.fx_run_steps },
        fx_drawer_excluded: { open_effect: "probe_flat", drawer: true, steps: root.gated("start", 100, 300) },
        // A drawer appearing mid-play on a kind that does not draw in one settles it.
        // The shipped dither kind, with its threshold sampled early and half-way.
        dither_runs: { open_effect: "dither", steps: root.dither_run_steps },
        dither_drawer: { open_effect: "dither", drawer: true, steps: root.fx_run_steps },
        dither_battery: { open_effect: "dither", steps: root.on_battery(100, 450) },
        dither_scale_zero: { open_effect: "dither", anim_scale: 0, steps: root.gated("start", 100, 450) },
        dither_hidden: { open_effect: "dither", hidden: true, steps: root.gated("start", 100, 450) },
        // A kind whose row says at_open ignores the late start and plays from start_open; a late kind ignores start_open.
        open_late_start: { open_effect: "probe_open", steps: root.gated("start", 50, 300) },
        open_start: { open_effect: "probe_open", steps: root.plays_steps("start_open") },
        // A popup asks to start before its window is shown: the start waits for it, and a key press before cancels it.
        open_pending: { open_effect: "probe_open", hidden: true, steps: root.pending_steps("start_open") },
        open_pending_key: { open_effect: "probe_open", hidden: true, steps: [["start_open"], ["wait", 20], ["skip_opening"], ["wait", 30], ["show"], ["wait", 50], ["sample", "first"], ["wait", 200], ["sample", "second"]] },
        // The same wait for a late kind, as in a drawer whose accent line takes no time.
        open_pending_late: { open_effect: "probe", hidden: true, steps: root.pending_steps("start") },
        late_start_open: { open_effect: "probe", steps: root.gated("start_open", 50, 300) },
        // The which-key has no accent line, so it plays whichever kind straight away.
        now_late: { open_effect: "probe", steps: root.plays_steps("start_now") },
        now_open: { open_effect: "probe_open", steps: root.plays_steps("start_now") },
        open_key: { open_effect: "probe_open", steps: [["begin_opening"], ["start_open"], ["until", "moving"], ["sample", "playing"], ["skip_opening"], ["sample", "after"]] },
        // The shipped sweep kind (280 ms, after the line): plays, plays in a drawer, and obeys the same gates.
        sweep_runs: { open_effect: "sweep", steps: root.fx_run_steps },
        sweep_drawer: { open_effect: "sweep", drawer: true, steps: root.fx_run_steps },
        sweep_battery: { open_effect: "sweep", steps: root.on_battery(100, 300) },
        sweep_scale_zero: { open_effect: "sweep", anim_scale: 0, steps: root.gated("start", 50, 300) },
        sweep_hidden: { open_effect: "sweep", hidden: true, steps: root.gated("start", 50, 300) },
        sweep_key: { open_effect: "sweep", steps: root.out_steps("finish") },
        // The shipped wipe kind (280 ms, after the line): the same gates as the sweep.
        wipe_runs: { open_effect: "wipe", steps: root.fx_run_steps },
        wipe_drawer: { open_effect: "wipe", drawer: true, steps: root.fx_run_steps },
        wipe_battery: { open_effect: "wipe", steps: root.on_battery(100, 300) },
        wipe_scale_zero: { open_effect: "wipe", anim_scale: 0, steps: root.gated("start", 50, 300) },
        wipe_hidden: { open_effect: "wipe", hidden: true, steps: root.gated("start", 50, 300) },
        wipe_key: { open_effect: "wipe", steps: root.out_steps("finish") },
        // The shipped rows kind (280 ms, after the line): the same gates as the wipe.
        rows_runs: { open_effect: "rows", steps: root.fx_run_steps },
        rows_drawer: { open_effect: "rows", drawer: true, steps: root.fx_run_steps },
        rows_battery: { open_effect: "rows", steps: root.on_battery(100, 300) },
        rows_scale_zero: { open_effect: "rows", anim_scale: 0, steps: root.gated("start", 50, 300) },
        rows_hidden: { open_effect: "rows", hidden: true, steps: root.gated("start", 50, 300) },
        rows_key: { open_effect: "rows", steps: root.out_steps("finish") },
        // The shipped motes kind (280 ms, after the line): the same gates again.
        motes_runs: { open_effect: "motes", steps: root.fx_run_steps },
        motes_drawer: { open_effect: "motes", drawer: true, steps: root.fx_run_steps },
        motes_battery: { open_effect: "motes", steps: root.on_battery(100, 300) },
        motes_scale_zero: { open_effect: "motes", anim_scale: 0, steps: root.gated("start", 50, 300) },
        motes_hidden: { open_effect: "motes", hidden: true, steps: root.gated("start", 50, 300) },
        motes_key: { open_effect: "motes", steps: root.out_steps("finish") },
        // The shipped mosaic kind (280 ms, after the line): the same gates again.
        mosaic_runs: { open_effect: "mosaic", steps: root.fx_run_steps },
        mosaic_drawer: { open_effect: "mosaic", drawer: true, steps: root.fx_run_steps },
        mosaic_battery: { open_effect: "mosaic", steps: root.on_battery(100, 300) },
        mosaic_scale_zero: { open_effect: "mosaic", anim_scale: 0, steps: root.gated("start", 50, 300) },
        mosaic_hidden: { open_effect: "mosaic", hidden: true, steps: root.gated("start", 50, 300) },
        mosaic_key: { open_effect: "mosaic", steps: root.out_steps("finish") },
        // The shipped band kind (280 ms, after the line): the same gates again.
        band_runs: { open_effect: "band", steps: root.fx_run_steps },
        band_drawer: { open_effect: "band", drawer: true, steps: root.fx_run_steps },
        band_battery: { open_effect: "band", steps: root.on_battery(100, 300) },
        band_scale_zero: { open_effect: "band", anim_scale: 0, steps: root.gated("start", 50, 300) },
        band_hidden: { open_effect: "band", hidden: true, steps: root.gated("start", 50, 300) },
        band_key: { open_effect: "band", steps: root.out_steps("finish") },
        // The shipped sync kind (300 ms, after the line): the same gates again.
        sync_runs: { open_effect: "sync", steps: root.fx_run_steps },
        sync_drawer: { open_effect: "sync", drawer: true, steps: root.fx_run_steps },
        sync_battery: { open_effect: "sync", steps: root.on_battery(100, 300) },
        sync_scale_zero: { open_effect: "sync", anim_scale: 0, steps: root.gated("start", 50, 300) },
        sync_hidden: { open_effect: "sync", hidden: true, steps: root.gated("start", 50, 300) },
        sync_key: { open_effect: "sync", steps: root.out_steps("finish") },
        // The shipped settle kind (280 ms, after the line): the same gates again.
        settle_runs: { open_effect: "settle", with_source: true, inset: 12, steps: root.fx_run_steps },
        settle_drawer: { open_effect: "settle", with_source: true, inset: 12, drawer: true, steps: root.fx_run_steps },
        settle_battery: { open_effect: "settle", with_source: true, inset: 12, steps: root.on_battery(100, 300) },
        settle_scale_zero: { open_effect: "settle", with_source: true, inset: 12, anim_scale: 0, steps: root.gated("start", 50, 300) },
        settle_hidden: { open_effect: "settle", with_source: true, inset: 12, hidden: true, steps: root.gated("start", 50, 300) },
        settle_key: { open_effect: "settle", with_source: true, inset: 12, steps: root.out_steps("finish") },
        // The shipped float kind (280 ms, after the line): the same gates again.
        float_runs: { open_effect: "float", steps: root.fx_run_steps },
        float_drawer: { open_effect: "float", drawer: true, steps: root.fx_run_steps },
        float_battery: { open_effect: "float", steps: root.on_battery(100, 300) },
        float_scale_zero: { open_effect: "float", anim_scale: 0, steps: root.gated("start", 50, 300) },
        float_hidden: { open_effect: "float", hidden: true, steps: root.gated("start", 50, 300) },
        float_key: { open_effect: "float", steps: root.out_steps("finish") },
        // The shipped vector kind (300 ms, after the line): the same gates again.
        vector_runs: { open_effect: "vector", steps: root.fx_run_steps },
        vector_drawer: { open_effect: "vector", drawer: true, steps: root.fx_run_steps },
        vector_battery: { open_effect: "vector", steps: root.on_battery(100, 300) },
        vector_scale_zero: { open_effect: "vector", anim_scale: 0, steps: root.gated("start", 50, 300) },
        vector_hidden: { open_effect: "vector", hidden: true, steps: root.gated("start", 50, 300) },
        vector_key: { open_effect: "vector", steps: root.out_steps("finish") },
        // The octagon path: a cut, square bar-side corners, a rising panel and an inset deeper than the cut.
        // A deep inset flattens the area outline to a box, which the edge trace must not follow.
        vector_cut: { open_effect: "vector", inset: 12, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 6, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        vector_cut_flat: { open_effect: "vector", shape: { kind: "octagon", w: 354, h: 500, cut: 12, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        // The shipped scan kind (280 ms, after the line): the same gates again.
        scan_runs: { open_effect: "scan", steps: root.fx_run_steps },
        scan_drawer: { open_effect: "scan", drawer: true, steps: root.fx_run_steps },
        scan_battery: { open_effect: "scan", steps: root.on_battery(100, 300) },
        scan_scale_zero: { open_effect: "scan", anim_scale: 0, steps: root.gated("start", 50, 300) },
        scan_hidden: { open_effect: "scan", hidden: true, steps: root.gated("start", 50, 300) },
        // A chamfered drawer: the host hands the effect the drawer body's outline, or the cover masks to a plain box over the chamfer tips.
        scan_drawer_cut: { open_effect: "scan", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "chamfer", step: 0, cut: 12 }, steps: root.fx_run_steps },
        scan_key: { open_effect: "scan", steps: root.out_steps("finish") },
        // The shipped shimmer kind (280 ms, after the line): the same gates again.
        shimmer_runs: { open_effect: "shimmer", steps: root.fx_run_steps },
        shimmer_drawer: { open_effect: "shimmer", drawer: true, steps: root.fx_run_steps },
        shimmer_battery: { open_effect: "shimmer", steps: root.on_battery(100, 300) },
        shimmer_scale_zero: { open_effect: "shimmer", anim_scale: 0, steps: root.gated("start", 50, 300) },
        shimmer_hidden: { open_effect: "shimmer", hidden: true, steps: root.gated("start", 50, 300) },
        shimmer_key: { open_effect: "shimmer", steps: root.out_steps("finish") },
        // The shipped print kind (290 ms, after the line): the same gates again.
        print_runs: { open_effect: "print", steps: root.fx_run_steps },
        print_drawer: { open_effect: "print", drawer: true, steps: root.fx_run_steps },
        print_battery: { open_effect: "print", steps: root.on_battery(100, 300) },
        print_scale_zero: { open_effect: "print", anim_scale: 0, steps: root.gated("start", 50, 300) },
        print_hidden: { open_effect: "print", hidden: true, steps: root.gated("start", 50, 300) },
        print_key: { open_effect: "print", steps: root.out_steps("finish") },
        // A cut and a slant frame: the host hands each moved effect the frame's outline, which CornerMask masks to. The
        // octagon keeps its top corners square (a bar above) and rises; the slant sits under a deeper inset.
        sweep_cut: { open_effect: "sweep", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        sweep_slant: { open_effect: "sweep", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        wipe_cut: { open_effect: "wipe", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        wipe_slant: { open_effect: "wipe", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        rows_cut: { open_effect: "rows", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        rows_slant: { open_effect: "rows", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        motes_cut: { open_effect: "motes", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        motes_slant: { open_effect: "motes", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        mosaic_cut: { open_effect: "mosaic", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        mosaic_slant: { open_effect: "mosaic", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        band_cut: { open_effect: "band", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        band_slant: { open_effect: "band", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        scan_cut: { open_effect: "scan", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        scan_slant: { open_effect: "scan", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        print_cut: { open_effect: "print", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        print_slant: { open_effect: "print", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        // Shimmer, vector and float under a cut, a slant and a round or pixel drawer: each masks its cover or glow to the frame outline.
        shimmer_cut: { open_effect: "shimmer", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        shimmer_slant: { open_effect: "shimmer", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        shimmer_drawer_round: { open_effect: "shimmer", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "round", step: 0, cut: 14 }, steps: root.fx_run_steps },
        shimmer_drawer_pixel: { open_effect: "shimmer", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "pixel", step: 3, cut: 14 }, steps: root.fx_run_steps },
        vector_octagon: { open_effect: "vector", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        vector_slant: { open_effect: "vector", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        vector_drawer_round: { open_effect: "vector", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "round", step: 0, cut: 14 }, steps: root.fx_run_steps },
        vector_drawer_pixel: { open_effect: "vector", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "pixel", step: 3, cut: 14 }, steps: root.fx_run_steps },
        float_cut: { open_effect: "float", inset: 6, rises: true, shape: { kind: "octagon", w: 354, h: 500, cut: 20, square: { top_left: false, top_right: false, bottom_right: true, bottom_left: true } }, steps: root.fx_run_steps },
        float_slant: { open_effect: "float", inset: 4, shape: { kind: "slant", w: 354, h: 500, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } }, steps: root.fx_run_steps },
        float_drawer_round: { open_effect: "float", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "round", step: 0, cut: 14 }, steps: root.fx_run_steps },
        float_drawer_pixel: { open_effect: "float", drawer: true, shape: { kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner: "pixel", step: 3, cut: 14 }, steps: root.fx_run_steps },
        fx_drawer_appears: { open_effect: "probe_flat", steps: root.out_steps("drawer_on") }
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

    // Set while an action runs, so a run it ends is told apart from one that ran its course.
    property bool acting: false
    function act(name) {
        root.acting = true;
        root.perform(name);
        root.acting = false;
    }

    function perform(name) {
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

    function check(name) {
        const open = lockon.open_progress;
        if (name === "rest") return !lockon.running;
        if (name === "moving") return (lockon.running && lockon.lockon > 0 && lockon.lockon < 1) || (lockon.fx_running && open > 0 && open < 1);
        if (name === "covered") return lockon.fx_running && host.item !== null && open < 0.2;
        if (name === "mid") return lockon.fx_running && open > 0.2 && open < 0.9;
        // Open-ended, so a stall that skips part of a 200 ms effect still leaves a frame to sample.
        if (name === "past_third") return lockon.fx_running && open > 0.3 && open < 1;
        return false;
    }

    // How often an effect started, counted on every change rather than sampled, so a case where nothing may play also
    // fails on a start that ended between two samples.
    property int starts: 0
    // When each run started and when the content first rose from 0 after it, on the Sequencer's clock. `runs` holds
    // each run's start, end and whether an action cut it short, so run.py can hold a full run to the kind's length.
    property var start_times: []
    property var runs: []
    property var content_rises: []
    property real content_before: lockon.lockon_content
    Connections {
        target: lockon
        function onRunningChanged() {
            if (!lockon.running) {
                const last = root.runs[root.runs.length - 1];
                if (last) root.runs[root.runs.length - 1] = Object.assign(last, { end: sequencer.now(), cut: root.acting });
                return;
            }
            root.starts++;
            root.start_times.push(sequencer.now());
            root.runs.push({ start: sequencer.now() });
        }
        function onLockon_contentChanged() {
            if (root.content_before === 0 && lockon.lockon_content > 0) root.content_rises.push(sequencer.now());
            root.content_before = lockon.lockon_content;
        }
    }

    function take() {
        return { starts: root.starts, lockon: lockon.lockon, content: lockon.lockon_content, running: lockon.running, open: lockon.open_progress, fx_running: lockon.fx_running, host_active: host.active, item: host.item !== null, item_progress: host.item ? host.item.progress : -1, item_st: host.item ? host.item.st === st : false, item_edge: host.item && host.item.edge_outline !== undefined ? host.item.edge_outline.length : -1, item_border: host.item && host.item.border_outline !== undefined ? host.item.border_outline.length : -1, item_outline: host.item && host.item.frame_outline !== undefined ? host.item.frame_outline.length : -1, scan: root.named_geometry(host.item, ["scan_glow", "scan_edge"]), level: host.item && host.item.level !== undefined ? host.item.level : -1, crop: host.item && host.item.crop !== undefined ? [host.item.crop.x, host.item.crop.y, host.item.crop.width, host.item.crop.height] : null };
    }

    Sequencer {
        id: sequencer
        steps: root.plan.steps
        active: true
        act: (name, arg) => root.act(name)
        check: root.check
        take: root.take
        limit: name => root.run_limit_ms
        onFinished: result => result_file.setText(JSON.stringify(Object.assign(result, { starts: root.starts, start_times: root.start_times, content_rises: root.content_rises, runs: root.runs, nominal_ms: root.nominal_ms, run_limit_ms: root.run_limit_ms })))
    }
}
