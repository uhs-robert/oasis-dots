import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.features.popups

PickerProvider {
    id: root

    name: "apps"
    title: "Apps"
    placeholder: root.to_next_empty ? "Search apps for an empty workspace" : "Search apps"
    columns: 4
    closes_picker: true

    // Opened with "next_empty": a pick goes to the next empty workspace first, so Esc leaves the current one in place.
    property bool to_next_empty: false
    // Entries waiting for that switch; one picked while it still runs joins them.
    property var pending_entries: []

    function refresh(arg) {
        root.to_next_empty = arg === "next_empty";
    }

    function icon_path(icon) {
        if (!icon) return Quickshell.iconPath("application-x-executable", true);
        if (icon.startsWith("/")) return "file://" + icon;
        return Quickshell.iconPath(icon, "application-x-executable");
    }

    function rebuild() {
        root.items = DesktopEntries.applications.values.filter(e => !e.noDisplay).map(e => ({
            id: e.id,
            label: e.name,
            description: e.comment !== "" ? e.comment : e.genericName,
            icon: e.icon,
            icon_path: root.icon_path(e.icon),
            keywords: [e.genericName].concat(Array.from(e.keywords), Array.from(e.categories)),
            entry: e
        }));
    }

    function activate(item) {
        const e = item.entry;
        if (!e) return;
        // Read now: the picker can be reopened in the other mode before its layer is gone.
        const to_next_empty = root.to_next_empty;
        Popups.after_close(() => {
            if (to_next_empty) root.launch_in_next_empty(e);
            else root.launch(e);
        });
    }

    function launch_in_next_empty(e) {
        root.pending_entries = root.pending_entries.concat([e]);
        switch_proc.running = true;
    }

    function launch(e) {
        if (e.runInTerminal) {
            const context = { command: ["sh", "-c", "t=\"$0\"; [ -x \"$t\" ] || t=\"${TERMINAL:-kitty}\"; exec \"$t\" \"$@\"", Paths.term_script, "-e"].concat(Array.from(e.command)) };
            if (e.workingDirectory !== "") context.workingDirectory = e.workingDirectory;
            Quickshell.execDetached(context);
        } else {
            e.execute();
        }
    }

    // The app starts on exit, not beside the switch, so a fast one cannot map on the old workspace. A failed switch still
    // starts it.
    Process {
        id: switch_proc
        command: ["hyprctl", "eval", "require('lib.act').run('workspace.next_empty')"]
        onExited: {
            const entries = root.pending_entries;
            root.pending_entries = [];
            for (const e of entries) root.launch(e);
        }
    }

    // Built once after startup and again only when desktop files change, so opening costs nothing.
    Component.onCompleted: Qt.callLater(root.rebuild)

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            Qt.callLater(root.rebuild);
        }
    }
}
