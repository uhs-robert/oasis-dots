import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.features.settings

// Harness for run.sh: opens a list longer than its window in a RowsSection, scrolls it, filters it and opens another
// one, and writes one PASS or FAIL line per step to $RESULT. A step fails when a row shows the wrong option or heading,
// and a scroll also fails when it rebuilds the rows that stay on the page, which is what makes a long list slow.
ShellRoot {
    id: root

    property string report: ""
    readonly property var long_list: Array.from({ length: 60 }, (_, i) => "row " + i)
    readonly property var long_groups: root.long_list.map((_, i) => i < 30 ? "One" : "Two")
    readonly property var other_list: Array.from({ length: 40 }, (_, i) => "other " + i)

    function find(item, matches) {
        if (matches(item)) return item;
        for (const child of item.children) {
            const hit = root.find(child, matches);
            if (hit) return hit;
        }
        return null;
    }

    function picker() {
        return root.find(section, item => item.objectName === "picker");
    }

    // The visible rows top to bottom, each with the heading item above it.
    function shown_rows() {
        const rows = [];
        const walk = item => {
            if (!item.visible) return;
            if (item.at !== undefined && item.base_radius !== undefined) rows.push({ row: item, heading: item.parent.children[0] });
            else item.children.forEach(walk);
        };
        walk(root.picker());
        return rows;
    }

    // A filtered row marks the matched letters with tags.
    function plain_text(item) {
        return item.text === undefined ? "" : item.text.replace(/<[^>]*>/g, "");
    }

    // What is wrong with the rows for `options`, the labels that should be listed, under `groups`; "" when all is right.
    function fault(options, groups) {
        const list = root.picker();
        const rows = root.shown_rows();
        const count = Math.min(options.length, list.window_size);
        if (rows.length !== count) return rows.length + " rows instead of " + count;
        for (let i = 0; i < count; i++) {
            const at = list.first_shown + i;
            const { row, heading } = rows[i];
            if (row.at !== at || !root.find(row, item => root.plain_text(item) === options[at])) return "row " + i + " does not show " + options[at];
            if (row.selected !== (at === list.cursor)) return "the highlight is wrong on " + options[at];
            const wants_heading = groups.length > 0 && (i === 0 || groups[at] !== groups[at - 1]);
            if (heading.visible !== wants_heading || wants_heading && heading.label !== groups[at]) return "the heading over " + options[at] + " is wrong";
        }
        return "";
    }

    function record(step, problem) {
        root.report += (problem === "" ? "PASS " : "FAIL ") + step + (problem === "" ? "" : ": " + problem) + "\n";
    }

    function check_scroll(delta, groups) {
        const list = root.picker();
        const before = root.shown_rows().map(r => r.row);
        const first = list.first_shown;
        list.move(delta);
        const kept = root.shown_rows().filter(r => before.indexOf(r.row) >= 0).length;
        let problem = root.fault(root.long_list, groups);
        if (list.first_shown === first) problem = "the list did not scroll";
        else if (kept < list.window_size - 1) problem = "kept " + kept + " of " + list.window_size + " rows";
        root.record("scroll by " + delta, problem);
    }

    // Spelled out rather than read from the list, so a filter that finds nothing fails too. The best match comes first:
    // a number that starts with the query, then one that only holds it.
    readonly property var matches: ({
            "1": [1, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 21, 31, 41, 51],
            "59": [59],
            "no such row": []
        })

    function check_filter(query) {
        const list = root.picker();
        list.query = query;
        list.cursor = 0;
        root.record("filter '" + query + "'", root.fault(root.matches[query].map(i => root.long_list[i]), []));
    }

    function open(options, groups) {
        section.open_list("List", options, options, options[0], () => {}, undefined, false, groups);
    }

    // The list fills its window and every row has its height and its place under the one before.
    function rows_laid_out() {
        const rows = root.shown_rows().map(r => r.row);
        if (rows.length === 0 || rows.length !== root.picker().window_size) return false;
        const tops = rows.map(row => row.mapToItem(section, 0, 0).y);
        return rows.every((row, i) => row.height > 0 && (i === 0 || tops[i] >= tops[i - 1] + rows[i - 1].height));
    }

    function check(name) {
        return name === "window shown" ? win.backingWindowVisible && section.visible : root.rows_laid_out();
    }

    function act(name, value) {
        const list = root.picker();
        switch (name) {
        case "open": return root.open(root.long_list, root.long_groups);
        case "check open": return root.record("open", root.fault(root.long_list, root.long_groups));
        case "cursor": list.cursor = value; return;
        case "scroll": return root.check_scroll(value, root.long_groups);
        case "filter": return root.check_filter(value);
        case "clear filter":
            list.query = "";
            return root.record("filter cleared", root.fault(root.long_list, root.long_groups));
        case "open another":
            section.hide_picker();
            root.open(root.other_list, []);
            return root.record("another list", root.fault(root.other_list, []));
        }
    }

    Sequencer {
        active: true
        act: (name, value) => root.act(name, value)
        check: name => root.check(name)
        steps: [
            ["until", "window shown"], ["open"], ["until", "rows laid out"], ["check open"],
            // From row 30 each step moves the first group's end, and with it a heading, through the page.
            ["cursor", 30], ["scroll", 1], ["scroll", 1], ["scroll", -1], ["scroll", -1],
            ["filter", "1"], ["filter", "59"], ["filter", "no such row"], ["filter", "1"], ["clear filter"],
            ["cursor", 45], ["open another"]
        ]
        onFinished: result => {
            if (result.missed) root.record("wait for " + result.missed.until, "not within " + result.missed.limit_ms + " ms");
            out.setText(root.report);
        }
    }

    // Stands in for SettingsPopup.
    QtObject {
        id: fake_popup
        readonly property var st: Style
        readonly property bool is_open: true
        readonly property bool in_pane: true
        function enter_pane() {
        }
    }

    FloatingWindow {
        id: win
        visible: true
        implicitWidth: 900
        implicitHeight: 1000

        RowsSection {
            id: section
            width: 900
            height: 1000
            popup: fake_popup
            rows: [{ label: "Row", desc: "d", values: () => ["a", "b"], text: v => v, value: () => "a", set: v => {} }]
        }
    }

    FileView {
        id: out
        path: Quickshell.env("RESULT")
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }
}
