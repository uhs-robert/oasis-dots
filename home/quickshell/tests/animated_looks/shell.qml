import QtQuick
import Quickshell
import Quickshell.Io
import QtTest
import qs.core

// Harness shell for run.py: plays workspace and window changes at an animated look and a generic one, then saves what
// each step left to result.json under $XDG_STATE_HOME, and quits.
ShellRoot {
    id: root

    readonly property var look: look_loader.item
    property var kept: ({})

    // Workspaces 1 to 3 with the focus on `focus`. `windows` sets a workspace's windows, adding it if it is new, `gone`
    // drops one, `alert` marks one, `shown` is one on screen without the focus.
    function scene(change) {
        const windows = Object.assign({ "1": ["a", "b"], "2": ["c"], "3": [] }, change.windows || {});
        return Object.keys(windows).filter(key => key !== change.gone).map(key => ({
            key: key,
            id: Number(key) || -1,
            windows: windows[key],
            focused: key === change.focus,
            active: key === change.shown,
            attention: key === change.alert
        }));
    }

    function icon_of(look, key, address) {
        for (let i = 0; i < look.cell_count; i++) {
            const cell = look.cell_at(i);
            if (!cell || cell.ws_key !== key) continue;
            const found = [];
            const walk = item => {
                if (item.modelData === address) found.push(item);
                for (const child of item.children) walk(child);
            };
            walk(cell.run);
            return found[0] || null;
        }
        return null;
    }

    function describe(cell) {
        const keys = cell.icon_keys.entries.map(entry => entry.key + (entry.leaving ? "-" : "")).join(" ");
        return cell.ws_key + (cell.leaving ? "-" : "") + "[" + keys + "]";
    }

    function take(label) {
        const cells = [];
        for (let i = 0; i < root.look.cell_count; i++) cells.push(root.look.cell_at(i));
        const focused = root.look.focused_cell;
        const of_key = key => cells.find(cell => cell.ws_key === key);
        const alert = of_key("2");
        return {
            cells: cells.map(root.describe).join(" "),
            focused: focused ? focused.ws_key : null,
            moves: root.look.moves.splice(0).join(" "),
            live: root.look.live,
            settled: root.at_rest(cells),
            same_icon: root.icon_of(root.look, "1", "a") === root.kept.icon,
            same_capped_icon: root.icon_of(capped, "1", "a") === root.kept.capped_icon,
            kept_cell_held: cells.indexOf(root.kept.cell) >= 0,
            second_icon_same: root.icon_of(root.look, "1", "b") === root.kept.second_icon,
            attention: !!alert && alert.attention,
            alert_live: !!alert && alert.alert_live,
            previous: cells.map(cell => cell.previous ? cell.previous.ws_key : "-").join(" "),
            last_icons: cells.map(cell => cell.last_icon ? cell.last_icon.modelData : "-").join(" "),
            icons_with_room: cells.map(cell => cell.icon_keys.entries.filter((entry, i) => cell.run.icon_at(i).room > 0).length).join(" "),
            clicks: fake_host.clicks.splice(0).join(", "),
            empty: cells.filter(cell => cell.empty).map(cell => cell.ws_key).join(" ")
        };
    }

    function at_rest(cells) {
        return cells.every(cell => !cell.leaving && cell.present === 1 && cell.gained === 1 && cell.lost === 1 && cell.lit === (cell.focused ? 1 : 0) && cell.icon_keys.entries.every(entry => !entry.leaving));
    }

    function check(name) {
        const cells = [];
        for (let i = 0; root.look && i < root.look.cell_count; i++) cells.push(root.look.cell_at(i));
        if (name === "live") return !!root.look && root.look.live;
        if (name === "settled") return root.at_rest(cells);
        if (name === "faded out") return cells.some(cell => cell.leaving && cell.present === 0);
        if (name === "half gone") return cells.some(cell => cell.leaving && cell.present < 0.6);
        return false;
    }

    function act(name, value) {
        if (name === "scene") fake_host.put(root.scene(value));
        else if (name === "keep") {
            root.kept = {
                icon: root.icon_of(root.look, "1", "a"),
                second_icon: root.icon_of(root.look, "1", "b"),
                capped_icon: root.icon_of(capped, "1", "a"),
                cell: root.look.cell_of(value || "2")
            };
        } else if (name === "ac") PowerSource.on_ac = value;
        else if (name === "shown") window.visible = value;
        else if (name === "click_cell") {
            // Past the icon.
            const cell = root.look.cell_of(value);
            pointer.mouseClick(cell, cell.width - 2, 2, Qt.LeftButton, Qt.NoModifier, -1);
        }
        else if (name === "click_icon") pointer.mouseClick(root.icon_of(root.look, value[0], value[1]), 8, 8, Qt.LeftButton, Qt.NoModifier, -1);
        else if (name === "loaded") look_loader.active = value;
    }

    TestEvent {
        id: pointer
    }

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    FakeHost {
        id: fake_host
        Component.onCompleted: fake_host.put(root.scene({ focus: "1" }))
    }

    FloatingWindow {
        id: window
        implicitWidth: 800
        implicitHeight: 200

        Loader {
            id: look_loader
            sourceComponent: ProbeLook { host: fake_host }
        }

        CappedLook {
            id: capped
            y: 100
            host: fake_host
        }
    }

    Sequencer {
        active: true
        act: (name, value) => root.act(name, value)
        check: name => root.check(name)
        take: label => root.take(label)
        steps: [
            ["until", "live"], ["keep"], ["sample", "start"],
            ["scene", { focus: "1", windows: { "1": ["a", "b", "x"] } }], ["wait", 30], ["sample", "opening"], ["until", "settled"], ["sample", "opened"],
            ["scene", { focus: "1" }], ["wait", 30], ["sample", "closing"], ["until", "settled"], ["sample", "closed"],
            ["scene", { focus: "1", windows: { "1": ["a"] } }], ["wait", 30], ["scene", { focus: "1" }], ["wait", 30], ["sample", "reopened"], ["until", "settled"],
            ["scene", { focus: "2" }], ["wait", 5], ["scene", { focus: "3" }], ["wait", 5], ["scene", { focus: "1" }], ["wait", 5], ["scene", { focus: "2" }], ["wait", 30], ["sample", "fast"], ["until", "settled"], ["sample", "fast settled"],
            // Hyprland reports no workspace on screen in passing.
            ["scene", {}], ["wait", 30], ["sample", "none shown"],
            ["scene", { shown: "2" }], ["wait", 30], ["sample", "focus elsewhere"],
            ["scene", { focus: "3" }], ["wait", 30], ["sample", "focus back"], ["until", "settled"],
            // A new workspace has the focus before the look has its cell, and goes again with the focus.
            ["scene", { focus: "5", windows: { "5": ["e"] } }], ["wait", 30], ["sample", "new focused"], ["until", "settled"],
            ["scene", { focus: "1" }], ["until", "half gone"], ["keep", "5"], ["click_cell", "5"], ["sample", "focused goes"],
            ["scene", { focus: "1", windows: { "5": ["e"] } }], ["wait", 30], ["until", "settled"], ["sample", "came back"],
            ["scene", { focus: "1" }], ["wait", 30], ["until", "settled"], ["sample", "gone"],
            ["click_cell", "2"], ["click_icon", ["1", "b"]], ["sample", "clicked"],
            ["scene", { focus: "3" }], ["wait", 30], ["scene", { focus: "3", alert: "2" }], ["wait", 30], ["sample", "alert mid switch"],
            ["ac", false], ["wait", 30], ["sample", "alert on battery"],
            ["scene", { focus: "2" }], ["wait", 30], ["sample", "cleared by a switch on battery"], ["ac", true], ["until", "settled"],
            ["scene", { focus: "1", alert: "2" }], ["wait", 30], ["scene", { focus: "1", gone: "2" }], ["wait", 30], ["sample", "alerted goes"], ["until", "settled"],
            ["scene", { focus: "1", windows: { "special:term": ["s"] } }], ["wait", 30], ["until", "settled"], ["sample", "special"],
            ["scene", { focus: "1" }], ["wait", 30], ["sample", "special goes"],
            ["shown", false], ["wait", 30], ["sample", "hidden while it goes"], ["shown", true], ["until", "live"],
            ["scene", { focus: "2" }], ["wait", 30], ["shown", false], ["wait", 10], ["sample", "hidden mid switch"], ["shown", true], ["until", "live"],
            ["scene", { focus: "1", gone: "2" }], ["wait", 30], ["loaded", false], ["wait", 30], ["loaded", true], ["wait", 30], ["sample", "look changed"],
            ["scene", { focus: "1" }], ["wait", 30], ["until", "live"], ["until", "settled"], ["sample", "filled late"],
            ["scene", { focus: "1", gone: "2" }], ["wait", 30], ["until", "settled"], ["scene", { focus: "1" }], ["wait", 30], ["until", "settled"], ["sample", "back in the middle"],
            ["scene", { focus: "1", windows: { "1": ["b", "a"] } }], ["wait", 30], ["until", "settled"], ["sample", "icons swapped"],
            // Its window is gone when it comes back, late enough that its icon would be too.
            ["scene", { focus: "1", windows: { "5": ["e"] } }], ["wait", 30], ["until", "settled"], ["scene", { focus: "1" }], ["until", "faded out"],
            ["scene", { focus: "1", windows: { "5": [] } }], ["wait", 30], ["until", "settled"], ["sample", "came back empty"],
            ["scene", { focus: "1", windows: { "6": ["p", "q", "r", "s", "t", "u"] } }], ["wait", 30], ["until", "settled"], ["sample", "capped"],
            ["scene", { focus: "1" }], ["until", "half gone"], ["sample", "capped goes"]
        ]
        onFinished: result => result_file.setText(JSON.stringify(result))
    }
}
