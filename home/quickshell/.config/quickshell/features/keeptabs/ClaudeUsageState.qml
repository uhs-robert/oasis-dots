pragma Singleton
import QtQuick
import Quickshell
import qs.core
import qs.features.clock
import "UsageProjection.js" as Proj

// `claude -p /usage`, refreshed every 10 min only on AC while agents run, and when one finishes.
Singleton {
    id: root

    property var rows: []
    property bool loading: false
    property string error: ""
    property double updated: 0

    readonly property int max_age_ms: 300000
    readonly property int timeout_ms: 60000
    readonly property int poll_ms: 600000

    // Warn once per reset window: session at 80%, any weekly limit at 90%.
    readonly property var warnings: root.rows.filter(r => r.percent >= (/session/i.test(r.label) ? 80 : 90))
    readonly property bool warning: root.warnings.length > 0
    // Persisted so a restart or reload doesn't warn again for the same window.
    readonly property var warned: store.values

    // The reset time wobbles between e.g. "6am" and "5:59am"; round to the hour.
    function reset_key(resets) {
        const m = /^(\w+ \d+),?\s*(\d+)(?::(\d+))?\s*(am|pm)/i.exec(resets || "");
        if (!m) return resets || "";
        const hour = (parseInt(m[2]) % 12 + (/pm/i.test(m[4]) ? 12 : 0) + (m[3] && parseInt(m[3]) >= 30 ? 1 : 0)) % 24;
        return m[1] + " " + hour;
    }

    JsonStore {
        id: store
        path: Paths.state_dir + "/claude_usage_warned.json"
        validate: raw => raw
    }

    onWarningsChanged: {
        if (root.rows.length === 0) return;
        const next = {};
        for (const r of root.warnings) {
            const key = r.label + "|" + root.reset_key(r.resets);
            next[key] = true;
            if (root.warned[key]) continue;
            const urgency = r.percent >= 95 ? "critical" : "normal";
            Quickshell.execDetached(["notify-send", "-a", "Claude usage", "-u", urgency, r.label + " at " + r.percent + "%", r.resets ? "Resets " + r.resets : ""]);
        }
        store.replace(next);
    }

    // A finished agent is exactly when usage just moved; the tooltip lists each session's state.
    property int done_count: 0
    Connections {
        target: KeeptabsState
        function onTooltipChanged() {
            const count = KeeptabsState.count("DONE");
            if (count > root.done_count && PowerSource.on_ac) root.refresh(true);
            root.done_count = count;
        }
    }

    // Epoch ms per `resets` text, from `date`; a text it could not read is absent, so its row shows no projection.
    property var reset_ms: ({})
    // Ticks the projections on while on AC; on battery they move on with each refresh().
    property double now_ms: Date.now()
    property var resolving: []
    property bool resolve_again: false

    // { shown, over, text, when, end_percent } for the line under a weekly bar, from UsageProjection.describe.
    function projection_of(row) {
        return Proj.describe(row.label, row.percent, root.reset_ms[row.resets], root.now_ms, h => TimeFormat.h24 ? TimeFormat.clock_of(h, 0) : TimeFormat.hour_of(h));
    }

    function resolve_resets() {
        if (resolver.busy) {
            root.resolve_again = true;
            return;
        }
        const specs = [];
        for (const r of root.rows) {
            if (!Proj.is_weekly(r.label) || specs.some(x => x.resets === r.resets)) continue;
            const spec = Proj.date_spec(Proj.reset_parts(r.resets, Date.now()));
            if (spec) specs.push({ resets: r.resets, spec: spec });
        }
        root.resolving = specs;
        if (specs.length === 0) {
            root.reset_ms = {};
            return;
        }
        resolver.command = ["sh", "-c", Proj.date_script, "sh"].concat(specs.map(x => x.spec));
        resolver.run();
    }

    onRowsChanged: root.resolve_resets()

    PolledCommand {
        id: resolver
        onFinished: (code, out) => {
            const lines = out.trim().split("\n");
            const next = {};
            root.resolving.forEach((x, i) => {
                const secs = parseInt(lines[i]);
                if (isFinite(secs)) next[x.resets] = secs * 1000;
            });
            root.reset_ms = next;
            root.now_ms = Date.now();
            if (root.resolve_again) {
                root.resolve_again = false;
                root.resolve_resets();
            }
        }
    }

    Timer {
        interval: 60000
        repeat: true
        running: PowerSource.on_ac && Object.keys(root.reset_ms).length > 0
        onTriggered: root.now_ms = Date.now()
    }

    // Matches "Current session: 15% used · resets Aug 31, 11pm (America/New_York)", the dash
    // variant, and extra clauses before the reset ("6% used · day 1 of 7 · resets ...").
    // The reset clause is optional so a line with no reset still parses.
    readonly property var line_pattern: /^(Current [^:]+):\s*(\d+)%\s*used(?:.*?[·-]\s*resets\s*(.+))?.*$/

    function refresh(force) {
        root.now_ms = Date.now();
        if (poll.busy) return;
        if (!force && root.updated > 0 && Date.now() - root.updated < root.max_age_ms) return;
        root.loading = true;
        root.error = "";
        poll.run();
    }

    function parse(result_text) {
        const out = [];
        for (const line of (result_text || "").split("\n")) {
            const m = root.line_pattern.exec(line.trim());
            if (!m) continue;
            out.push({ label: m[1], percent: parseInt(m[2]), resets: m[3] ? m[3].trim() : "" });
        }
        return out;
    }

    // Sets `rows`/`updated` or `error` from the command's JSON, then the exit-code error if none was set.
    function apply_output(code, text) {
        try {
            const data = JSON.parse(text);
            if (data.is_error) {
                root.error = "claude /usage reported an error";
            } else {
                const parsed = root.parse(data.result);
                if (parsed.length === 0) {
                    root.error = "could not parse usage output";
                } else {
                    root.rows = parsed;
                    root.updated = Date.now();
                    root.error = "";
                }
            }
        } catch (e) {
            root.error = "claude /usage failed: " + e;
        }
        if (code !== 0 && !root.error) root.error = "claude /usage exited with code " + code;
        root.loading = false;
    }

    PolledCommand {
        id: poll
        command: ["env", "-u", "TMUX", "-u", "TMUX_PANE", "claude", "-p", "/usage", "--output-format", "json", "--no-session-persistence"]
        enabled: PowerSource.on_ac && KeeptabsState.available
        interval_ms: root.poll_ms
        // The tick only asks; refresh() applies the max-age rule.
        auto_run: false
        timeout_ms: root.timeout_ms
        onDue: root.refresh(false)
        onFinished: (code, out) => root.apply_output(code, out)
    }
}
