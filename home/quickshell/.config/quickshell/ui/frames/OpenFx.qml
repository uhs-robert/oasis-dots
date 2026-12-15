import QtQuick
import "OpenEffects.js" as OpenEffects

// Hosts the open effect of a frame. The Loader is inactive at rest, so the effect exists only while it plays and
// nothing animates or stays alive once it settles. An effect item declares `property real progress: 0` (so its first
// frame is the covered start), `property var st` and `property real inset` (how far in from the host's edge an effect
// that covers only the inner screen draws), `property real radius` (the corner radius there) and `property Item source_item` (the frame's content layer), reads only those and runs no animation of its own; LockOn owns the clock.
Loader {
    id: root

    required property var st
    property real progress: 1
    property bool running: false
    property real inset: 0
    // The corner radius of the area inside `inset`, for an effect that must stay inside a rounded frame.
    property real radius: 0
    // The item whose picture an effect reads, the frame's content layer.
    property Item source_item: null
    property var registry: OpenEffects.rows

    readonly property string file: OpenEffects.file_of(root.st.open_effect, root.registry)

    active: root.running && root.visible && root.file !== ""
    source: root.active ? Qt.resolvedUrl("open/" + root.file) : ""

    // A Binding, not setSource, so the effect follows progress and the style for its whole run.
    Binding { target: root.item; property: "progress"; value: root.progress; when: root.item !== null }
    Binding { target: root.item; property: "st"; value: root.st; when: root.item !== null }
    Binding { target: root.item; property: "inset"; value: root.inset; when: root.item !== null }
    Binding { target: root.item; property: "radius"; value: root.radius; when: root.item !== null }
    Binding { target: root.item; property: "source_item"; value: root.source_item; when: root.item !== null }
}
