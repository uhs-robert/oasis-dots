import QtQuick
import Quickshell
import Quickshell.Io
import qs.features.popups
import qs.features.power

// Harness shell for run.py: shows the real PowerConfirm, presses keys on it at set times, saves what answered each
// press and how many click targets were live to result.json under $XDG_STATE_HOME, and quits.
ShellRoot {
    id: root

    property int confirmed: 0
    property int cancelled: 0

    function press(key, repeat) {
        const before = [root.confirmed, root.cancelled];
        confirm_row.handle_key({ key: key, isAutoRepeat: repeat, accepted: false });
        return root.confirmed > before[0] ? "yes" : root.cancelled > before[1] ? "no" : "";
    }

    // MouseArea's own `enabled` ignores its parents', but a click does not reach an area under a disabled one.
    function live_clicks(item) {
        let n = item instanceof MouseArea && item.enabled && item.parent.enabled ? 1 : 0;
        for (const child of item.children) n += root.live_clicks(child);
        return n;
    }

    function take(label) {
        return {
            clicks: root.live_clicks(confirm_row),
            enter: root.press(Qt.Key_Return, false),
            keypad_enter: root.press(Qt.Key_Enter, false),
            held_enter: root.press(Qt.Key_Return, true),
            y: root.press(Qt.Key_Y, false),
            escape: root.press(Qt.Key_Escape, false),
        };
    }

    function act(name, value) {
        if (name === "visible") confirm_row.visible = value;
        else if (name === "popup") Popups.open_name = value;
        else if (name === "action") confirm_row.action = value;
        else if (name === "question") confirm_row.question = value;
    }

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    FloatingWindow {
        implicitWidth: 500
        implicitHeight: 300

        PowerConfirm {
            id: confirm_row
            visible: false
            action: "lock"
            onConfirmed: root.confirmed++
            onCancelled: root.cancelled++
        }
    }

    // Each reason for the question to appear is sampled at once, then again well past the double-click interval.
    Sequencer {
        active: true
        act: (name, value) => root.act(name, value)
        take: label => root.take(label)
        steps: {
            const settle = ["wait", Qt.styleHints.mouseDoubleClickInterval + 300];
            const reasons = [["shown", "visible", true], ["popup opened", "popup", "power"], ["new action", "action", "reboot"], ["new question", "question", "Proceed?"]];
            const out = [["wait", 200]];
            for (const [label, name, value] of reasons) out.push([name, value], ["sample", label + ", at once"], settle, ["sample", label + ", later"]);
            out.push(["visible", false], settle, ["visible", true], ["sample", "shown again, at once"]);
            return out;
        }
        onFinished: result => result_file.setText(JSON.stringify(result))
    }
}
