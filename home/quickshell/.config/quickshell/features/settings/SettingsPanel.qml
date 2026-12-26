import QtQuick
import qs.theme
import qs.ui.scroll

// The docked panel beside (or, when `stacked`, under) a settings pane. The pane's help card goes into `help_host`
// and a section's preview into `preview_host`; a pane with no preview gives the help card the whole panel.
// Only `st` tokens: a style restyles the panel through them, never by branching here.
Item {
    id: root

    property var st: Style
    // Help and preview side by side instead of one above the other, for a panel docked under the rows.
    property bool stacked: false
    // Clear space right of the panel, where the help card's scroll caret goes.
    property real right_room: 0
    readonly property Item help_host: help_slot
    readonly property Item preview_host: preview_slot
    readonly property Item gallery_host: gallery_slot
    // Above 0 the pane docks a gallery: the help card and the preview share a band this tall over it, side by side, so
    // the gallery never moves as the preview comes and goes.
    property real band_height: 0
    readonly property bool banded: root.band_height > 0
    // A short panel gives the gallery the larger part; the band's text scrolls.
    readonly property real band_room: Math.min(root.band_height, Math.round(root.height * 0.4))
    readonly property real gap: Style.px(12)
    // childrenRect counts hidden children, and the help card hides while a list is open.
    function shown_height(host) {
        let h = 0;
        for (const child of host.children) if (child.visible) h = Math.max(h, child.y + child.height);
        return h;
    }
    readonly property real help_content: root.shown_height(help_slot)
    readonly property real preview_height: root.shown_height(preview_slot)
    readonly property bool has_preview: root.preview_height > 0
    // The help card's height, for a list a pane puts there in place of the card (PickerList.list_host).
    readonly property real help_room: help_flick.height

    // A preview is pinned to the panel's top (or its right half when stacked) and the help card takes the rest, so
    // neither the focused row's text nor an open list hiding the card moves the preview.
    readonly property bool help_beside: (root.stacked || root.banded) && root.has_preview

    function reset_help_scroll() {
        help_flick.contentY = 0;
    }

    Flickable {
        id: help_flick
        objectName: "help"
        x: 0
        y: root.stacked || root.banded || !root.has_preview ? 0 : root.preview_height + root.gap
        width: root.help_beside ? Math.round((root.width - root.gap) / 2) : root.width
        height: root.banded ? root.band_room : Math.max(0, root.height - help_flick.y)
        clip: true
        contentWidth: width
        contentHeight: root.help_content
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: help_slot
            width: help_flick.width
            height: root.help_content
        }
    }

    ScrollCue {
        target: help_flick
        st: root.st
        gutter: root.help_beside ? root.gap : root.right_room
    }

    Item {
        id: preview_slot
        x: root.help_beside ? help_flick.width + root.gap : 0
        y: 0
        width: root.width - x
        // An oversized preview is cut at the panel's edge rather than drawn past the drawer.
        height: Math.min(root.preview_height, root.banded ? root.band_room : root.height - y)
        clip: true
    }

    Item {
        id: gallery_slot
        visible: root.banded
        y: root.band_room + root.gap
        width: root.width
        height: Math.max(0, root.height - gallery_slot.y)
    }
}
