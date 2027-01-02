import QtQuick
import "Effects.js" as Effects

// The Modern directory change: the folders both paths share stand still, the old end fades off and the new end rises
// into place. Each part is a whole label clipped at the split, never a substring, so no glyph moves when the resting
// label takes over.
Item {
    id: root

    required property var host
    readonly property bool replaces_label: true

    readonly property string kept: Effects.shared_folders(before.drawn, after.drawn)
    readonly property real split: kept_measure.implicitWidth

    DirectoryLabel {
        id: after
        host: root.host
        visible: false
    }

    DirectoryLabel {
        id: before
        host: root.host
        visible: false
        width: root.host.old_width
        text: root.host.old_text
    }

    Text {
        id: kept_measure
        visible: false
        text: root.kept
        font.family: root.host.font_family
        font.pixelSize: root.host.font_size
    }

    Item {
        width: root.split
        height: parent.height
        clip: true

        DirectoryLabel { host: root.host }
    }

    Item {
        x: root.split
        // The room can shrink in this same change (a longer app name), below the width the old path had.
        width: Math.max(0, Math.min(root.host.old_width, root.host.width) - root.split)
        height: parent.height
        clip: true
        opacity: root.host.old_opacity * Effects.crumb_out(root.host.progress)

        DirectoryLabel {
            host: root.host
            x: -root.split
            width: root.host.old_width
            text: root.host.old_text
        }
    }

    Item {
        x: root.split
        y: Effects.crumb_drop(root.host.progress)
        // A little past the edge, for the last glyph's antialiasing.
        width: Math.max(0, root.host.width - root.split) + 2
        height: parent.height
        clip: true
        opacity: Effects.crumb_in(root.host.progress)

        DirectoryLabel {
            host: root.host
            x: -root.split
        }
    }
}
