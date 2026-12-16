import QtQuick
// Quickshell installs a folder's types only when a scanned file imports it. The effects load by url, so this import lets them name the shared CornerMask.
import "open"
import "OpenEffects.js" as OpenEffects

// Hosts the open effect of a frame. The Loader is inactive at rest, so the effect exists only while it plays and
// nothing animates or stays alive once it settles. An effect item declares `property real progress: 0` (so its first
// frame is the covered start), `property var st`, `property real inset` (how far in from the host's edge an effect
// that covers only the inner screen draws), `property Item source_item` (the frame's content layer) and `property bool rises`
// (the panel grows upward from a bottom bar), reads only those and runs no animation of its own; LockOn owns the clock.
// An effect that must stay inside the frame declares `property var frame_outline` (FrameOutline.js: the frame's fill outline as
// a closed [[x, y], ...] loop, moved in by the frame's border and `inset`, with its origin at the area inside `inset`)
// and hands it to CornerMask. An older effect may instead declare `top_left_radius`, `top_right_radius`, `bottom_left_radius`
// and `bottom_right_radius` (the corner radii there, each a `property real`), `property real border_width` (the frame
// border just outside `inset`, 0 where there is none), `property real cut` (the corner cut of an octagon frame inside
// `inset`, 0 for none, negative when the inset is deeper than the cut) and `property var square` (the corners that touch
// the bar and stay whole, PanelCuts.js) and `property bool slant_frame` (the frame is Oasis's SlantFrame, so its bottom
// corners are cut at the slant; false in a drawer). Every Binding below is guarded, so an effect without a property logs nothing.
Loader {
    id: root

    required property var st
    property real progress: 1
    property bool running: false
    property real inset: 0
    // The corner radii of the area inside `inset`, for an effect that must stay inside a rounded frame.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // The width of the frame border that lies just outside `inset`, for an effect that draws over it: the frame border
    // width of a bordered float, 0 in a drawer and in a style that draws no frame border.
    property real border_width: 0
    // The item whose picture an effect reads, the frame's content layer.
    property Item source_item: null
    // The panel grows upward from a bottom bar.
    property bool rises: false
    // The corner cut of the area inside `inset` (an octagon frame; 0 for none) and the corners that stay square because they touch the bar (PanelCuts.js `square`), for an effect that must stay inside a cut frame.
    property real cut: 0
    property var square: ({ top_left: false, top_right: false, bottom_right: false, bottom_left: false })
    // The frame is a SlantFrame (st.slant_frame), whose bottom corners are cut at the slant, for an effect that must stay inside it.
    property bool slant_frame: false
    // The frame's fill outline for an effect that declares `frame_outline` (see above); empty is a plain rectangle.
    property var frame_outline: []
    property var registry: OpenEffects.rows

    readonly property string file: OpenEffects.file_of(root.st.open_effect, root.registry)

    active: root.running && root.visible && root.file !== ""
    source: root.active ? Qt.resolvedUrl("open/" + root.file) : ""

    // A Binding, not setSource, so the effect follows progress and the style for its whole run.
    Binding { target: root.item; property: "progress"; value: root.progress; when: root.item !== null }
    Binding { target: root.item; property: "st"; value: root.st; when: root.item !== null }
    Binding { target: root.item; property: "inset"; value: root.inset; when: root.item !== null }
    Binding { target: root.item; property: "top_left_radius"; value: root.top_left_radius; when: root.item !== null && root.item.hasOwnProperty("top_left_radius") }
    Binding { target: root.item; property: "top_right_radius"; value: root.top_right_radius; when: root.item !== null && root.item.hasOwnProperty("top_right_radius") }
    Binding { target: root.item; property: "bottom_left_radius"; value: root.bottom_left_radius; when: root.item !== null && root.item.hasOwnProperty("bottom_left_radius") }
    Binding { target: root.item; property: "bottom_right_radius"; value: root.bottom_right_radius; when: root.item !== null && root.item.hasOwnProperty("bottom_right_radius") }
    Binding { target: root.item; property: "border_width"; value: root.border_width; when: root.item !== null && root.item.hasOwnProperty("border_width") }
    Binding { target: root.item; property: "rises"; value: root.rises; when: root.item !== null }
    Binding { target: root.item; property: "cut"; value: root.cut; when: root.item !== null && root.item.hasOwnProperty("cut") }
    Binding { target: root.item; property: "square"; value: root.square; when: root.item !== null && root.item.hasOwnProperty("square") }
    Binding { target: root.item; property: "slant_frame"; value: root.slant_frame; when: root.item !== null && root.item.hasOwnProperty("slant_frame") }
    Binding { target: root.item; property: "frame_outline"; value: root.frame_outline; when: root.item !== null && root.item.hasOwnProperty("frame_outline") }
    Binding { target: root.item; property: "source_item"; value: root.source_item; when: root.item !== null }
}
