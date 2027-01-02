import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.core
import qs.theme
import qs.features.notifications

// Harness for run.sh: puts the real toast stack through changes that land in the middle of a motion, in each style that
// has one, and writes one PASS or FAIL line per case to $RESULT. After each case the stack must match the state: every
// shown toast at rest in its place and taking clicks, nothing else on screen, and no window once the last one is gone.
ShellRoot {
    id: root

    readonly property var styles: ["ff7", "halflife", "modern", "neovim"]
    property string tested: ""
    property int last_id: 0
    property string report: ""

    component FakeNotification: QtObject {
        property int id
        property string summary
        property string body: "A body line"
        property string appName: "Test"
        property string appIcon: ""
        property string image: ""
        property string desktopEntry: ""
        property int urgency: NotificationUrgency.Normal
        property var actions: []
        property bool resident: false
        property int expireTimeout: 0
        signal closed
        function dismiss() {
            closed();
            destroy();
        }
    }

    Component {
        id: notification
        FakeNotification {}
    }

    NotificationToasts {
        id: stack
    }

    function cards() {
        const found = [];
        const walk = item => {
            if (item.click_region !== undefined) found.push(item);
            else for (const child of item.children) walk(child);
        };
        walk(stack.contentItem);
        return found.sort((a, b) => a.y - b.y);
    }

    function card_of(summary) {
        return root.cards().find(card => card.summary === summary);
    }

    function entry_of(summary) {
        return NotificationState.toasts.find(entry => entry.notification.summary === summary);
    }

    function add(summary, id) {
        const entry = NotificationState.make_entry(notification.createObject(root, { id: id || ++root.last_id, summary: summary }), false);
        NotificationState.history = [entry].concat(NotificationState.history);
        NotificationState.toasts = [entry].concat(NotificationState.toasts);
    }

    // What keeps the stack from being at rest on the state's toasts; "" when nothing does.
    function fault() {
        const wanted = NotificationState.visible_toasts.map(entry => entry.notification.summary);
        const cards = root.cards();
        if (cards.length !== wanted.length) return cards.length + " cards for " + wanted.length + " toasts";
        if (stack.visible !== wanted.length > 0) return "the window is " + (stack.visible ? "still up" : "down");
        let y = 0;
        for (let i = 0; i < cards.length; i++) {
            const card = cards[i];
            if (card.summary !== wanted[i]) return card.summary + " in the place of " + wanted[i];
            if (card.leaving || card.due || card.sliding || !card.enabled) return card.summary + " is still moving";
            if (card.opacity !== 1 || card.empty || card.lit !== 0) return card.summary + " is not fully drawn";
            if (card.x !== 0 || card.width !== card.full_width || card.height !== card.implicitHeight) return card.summary + " is not fully open";
            if (card.transform.some(part => part.xScale !== undefined && part.xScale !== 1)) return card.summary + " is scaled";
            if (Math.abs(card.y - y) > 0.5) return card.summary + " at " + card.y + " instead of " + y;
            if (card.click_region.x !== Math.round(card.x) || card.click_region.width < card.width - 1 || card.click_region.height < card.height - 1 || card.click_region.y !== Math.round(card.y)) return card.summary + " does not take clicks";
            y += card.height + 8;
        }
        return "";
    }

    property var problems: []
    function expect(holds, problem) {
        if (!holds) root.problems.push(problem);
    }

    readonly property var acts: ({
        test: style => {
            root.tested = style;
            Style.set(style);
        },
        style: name => Style.set(name),
        add: summary => root.add(summary),
        // Two in one tick, as a burst arrives.
        burst: summaries => summaries.forEach(summary => root.add(summary)),
        hide: summary => NotificationState.hide_toast(root.entry_of(summary)),
        dismiss: summary => NotificationState.dismiss(root.entry_of(summary)),
        // The center dismisses a toast's notification while its card is on its way out.
        drop_from_history: summary => NotificationState.dismiss(NotificationState.history.find(entry => entry.notification.summary === summary)),
        click: summary => {
            root.card_of(summary).open_default();
            root.expect(!root.entry_of(summary), "a click left " + summary + " in the state");
        },
        // As handle_notification does for a replaces_id update.
        replace: ([summary, next]) => {
            const old = root.entry_of(summary);
            NotificationState.remove_entry(old);
            root.add(next, old.id);
        },
        hover: summary => {
            root.entry_of(summary).paused = true;
            root.card_of(summary).hover_held = true;
        },
        focus: () => NotificationState.focus_toast("next"),
        power: on => PowerSource.on_ac = on,
        leaving: summary => {
            const card = root.card_of(summary);
            root.expect(card && card.leaving, summary + " does not play its leaving");
            root.expect(!card || card.click_region.width === 0 && card.click_region.height === 0 && !card.enabled, summary + " takes clicks while it leaves");
            root.expect(!card || !card.selected, summary + " is selected while it leaves");
        },
        // Offscreen windows map at once, so the card is told it has none.
        unmap: summary => root.card_of(summary).on_screen = false,
        map: summary => root.card_of(summary).on_screen = true,
        still: summary => root.expect(!root.card_of(summary).sliding && root.card_of(summary).distance === 0, summary + " slides while it is not on screen"),
        undisturbed: summary => {
            const card = root.card_of(summary);
            root.expect(card.typed === 1, summary + " is still being typed");
            root.expect(card.transform.every(part => !part.angle && !part.x), summary + " is still moved by its old arrival");
        },
        ignores_hover: summary => root.expect(root.card_of(summary).moving, summary + " heeds the cursor while it rides up"),
        unpaused: summary => root.expect(!root.entry_of(summary).paused, summary + " would never expire"),
        check: name => {
            root.report += (root.problems.length ? "FAIL " : "PASS ") + root.tested + ": " + name + root.problems.map(problem => "\n  " + problem).join("") + "\n";
            root.problems = [];
        },
        clear: () => NotificationState.hide_all_toasts()
    })

    function case_of(name, steps) {
        return steps.concat([["until", "at rest"], ["check", name], ["clear"], ["until", "at rest"]]);
    }

    function cases(style) {
        const next = root.styles[(root.styles.indexOf(style) + 1) % root.styles.length];
        return [
            ["test", style],
            ["wait", 50],
            ...root.case_of("hidden before its first frame", [["add", "a"], ["hide", "a"]]),
            ...root.case_of("pushed while the window is not up", [["add", "a"], ["until", "at rest"], ["unmap", "a"], ["add", "b"], ["still", "a"], ["map", "a"]]),
            ...root.case_of("the window goes mid-push", [["add", "a"], ["until", "at rest"], ["add", "b"], ["wait", 30], ["unmap", "a"], ["still", "a"], ["map", "a"]]),
            ...root.case_of("hidden while it arrives", [["add", "a"], ["wait", 50], ["hide", "a"], ["leaving", "a"]]),
            ...root.case_of("dismissed while it arrives", [["add", "a"], ["wait", 50], ["dismiss", "a"]]),
            ...root.case_of("hidden while it waits for its place", [["add", "a"], ["until", "at rest"], ["add", "b"], ["wait", 20], ["hide", "b"]]),
            ...root.case_of("a burst", [["burst", ["a", "b", "c"]], ["wait", 30], ["add", "d"]]),
            ...root.case_of("a push while another leaves", [["burst", ["a", "b"]], ["until", "at rest"], ["hide", "b"], ["leaving", "b"], ["wait", 40], ["add", "c"]]),
            ...root.case_of("all leave at once", [["burst", ["a", "b", "c"]], ["until", "at rest"], ["clear"]]),
            ...root.case_of("clicked while it arrives", [["burst", ["a", "b"]], ["wait", 40], ["click", "b"]]),
            ...root.case_of("replaced at rest", [["burst", ["a", "b"]], ["until", "at rest"], ["replace", ["a", "a2"]]]),
            ...root.case_of("replaced while it arrives", [["burst", ["a", "b"]], ["wait", 40], ["replace", ["b", "b2"]]]),
            ...root.case_of("its notification dies while it leaves", [["burst", ["a", "b"]], ["until", "at rest"], ["hide", "b"], ["wait", 30], ["drop_from_history", "b"]]),
            ...root.case_of("more than fit, and back", [["burst", ["a", "b", "c", "d", "e"]], ["until", "at rest"], ["hover", "a"], ["add", "f"], ["leaving", "a"], ["unpaused", "a"], ["wait", 40], ["hide", "f"]]),
            ...root.case_of("focused while one leaves", [["burst", ["a", "b"]], ["until", "at rest"], ["focus"], ["hide", "b"], ["leaving", "b"]]),
            ...root.case_of("a style switch mid-motion", [["burst", ["a", "b"]], ["until", "at rest"], ["hide", "b"], ["add", "c"], ["wait", 40], ["style", next]]),
            ["style", style],
            ["style", "nes"],
            ...root.case_of("a switch from a style that is still typing", [["add", "a"], ["wait", 60], ["style", style], ["wait", 30], ["undisturbed", "a"]]),
            ...(style === "halflife" ? root.case_of("another rides up as one folds", [["burst", ["a", "b"]], ["until", "at rest"], ["hide", "b"], ["until", "folding"], ["ignores_hover", "a"]]) : []),
            ...root.case_of("a switch to a style without a motion", [["burst", ["a", "b"]], ["until", "at rest"], ["hide", "b"], ["add", "c"], ["wait", 40], ["style", "metroid"]]),
            ["style", style],
            ...root.case_of("unplugged mid-motion", [["burst", ["a", "b"]], ["until", "at rest"], ["hide", "b"], ["add", "c"], ["wait", 40], ["power", false]]),
            ...root.case_of("on battery", [["add", "a"], ["until", "at rest"], ["hide", "a"]]),
            ["power", true]
        ];
    }

    FileView {
        id: result_file
        path: Quickshell.env("RESULT")
        blockWrites: true
    }

    Sequencer {
        active: true
        steps: root.styles.reduce((steps, style) => steps.concat(root.cases(style)), [])
        act: (name, arg) => root.acts[name](arg)
        check: name => name === "folding" ? root.cards().some(card => card.folded > 0) : root.fault() === ""
        onFinished: result => {
            if (result.missed) root.report += "FAIL " + root.tested + ": never came to rest at step " + JSON.stringify(result.log.slice(-6).map(step => step.slice(1))) + ": " + root.fault() + "\n";
            result_file.setText(root.report);
            Qt.quit();
        }
    }
}
