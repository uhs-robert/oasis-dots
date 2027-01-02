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

    function check_filter(query) {
        const list = root.picker();
        list.query = query;
        list.cursor = 0;
        root.record("filter '" + query + "'", root.fault(list.results.map(r => root.long_list[r.index]), []));
    }

    function open(options, groups) {
        section.open_list("List", options, options, options[0], () => {}, undefined, false, groups);
    }

    Component.onCompleted: opening.start()

    // The pane needs a laid out window before it knows how many rows fit.
    Timer {
        id: opening
        interval: 500
        onTriggered: {
            root.open(root.long_list, root.long_list.map((_, i) => i < 30 ? "One" : "Two"));
            checking.start();
        }
    }

    Timer {
        id: checking
        interval: 500
        onTriggered: {
            const list = root.picker();
            const groups = list.groups;
            root.record("open", root.fault(root.long_list, groups));
            // From here each step moves the first group's end, and with it a heading, through the page.
            list.cursor = 30;
            for (const delta of [1, 1, -1, -1]) root.check_scroll(delta, groups);
            for (const query of ["1", "59", "no such row", "1"]) root.check_filter(query);
            list.query = "";
            root.record("filter cleared", root.fault(root.long_list, groups));
            list.cursor = 45;
            section.hide_picker();
            root.open(root.other_list, []);
            root.record("another list", root.fault(root.other_list, []));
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
