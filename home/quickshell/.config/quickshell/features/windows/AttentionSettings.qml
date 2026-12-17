pragma Singleton
import QtQuick
import Quickshell
import qs.core

// Whether the bar marks workspaces whose windows asked for attention, saved in attention_marks.json.
Singleton {
    id: root

    readonly property bool enabled: store.values.enabled

    function set_enabled(on) {
        store.set_key("enabled", on);
    }

    JsonStore {
        id: store
        path: Paths.state_dir + "/attention_marks.json"
        defaults: ({ enabled: true })
        validate: raw => ({ enabled: raw.enabled !== false })
    }
}
