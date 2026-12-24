import QtQuick
import Quickshell
import Quickshell.Io
import qs.features.weather.views.shared

// Harness shell for run.py: squeezes BattleMessage narrow, widens it, then gives it longer titles, and saves what its
// text lines look like at each sample to result.json under $XDG_STATE_HOME, then quits.
ShellRoot {
    id: root

    readonly property string long_title: "Particularly Dangerous Situation Severe Thunderstorm Warning"

    function texts(item) {
        let found = [];
        for (const child of item.children) {
            if (child.lineCount !== undefined) found.push(child);
            found = found.concat(root.texts(child));
        }
        return found;
    }

    function take(label) {
        return {
            box_height: message.implicitHeight,
            width: message.width,
            lines: root.texts(message).map(t => ({
                text: t.text,
                truncated: t.truncated,
                line_count: t.lineCount,
                // Space between the drawn text, centred in its item, and what stands left of it in the same row (the orb).
                gap: t.parent.children[0] === t ? 0 : t.x + (t.width - t.contentWidth) / 2 - (t.parent.children[0].x + t.parent.children[0].width)
            }))
        };
    }

    function act(name, value) {
        if (name === "width") message.width = value;
        else if (name === "event") message.alert = { event: value, ends: "2026-12-25T07:00:00-05:00" };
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
        implicitHeight: 200

        BattleMessage {
            id: message
            width: 80
            height: implicitHeight
            alert: ({ event: "Flood Watch", ends: "2026-12-25T07:00:00-05:00" })
            more: 1
        }
    }

    Sequencer {
        active: true
        act: (name, value) => root.act(name, value)
        take: label => root.take(label)
        steps: [["wait", 200], ["width", 370], ["wait", 300], ["sample", "widened"],
            ["event", root.long_title], ["wait", 300], ["sample", "two_lines"],
            ["event", [root.long_title, root.long_title, root.long_title].join(" ")], ["wait", 300], ["sample", "too_long"]]
        onFinished: result => result_file.setText(JSON.stringify(result))
    }
}
