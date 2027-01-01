import QtQuick
import qs.features.windows

// One window in an AnimatedIcons run. `present` runs as its window opens and back as it closes; `room` is its share of
// the run, also 0 while it is behind the "+N". The look moves, clips or fades `art`; children are drawn in it, over the
// icon.
Item {
    id: root

    // The window's address.
    required property string modelData
    required property int index
    required property Item run

    readonly property Item cell: root.run.cell
    readonly property Item look: root.cell.look
    readonly property bool leaving: root.cell.icon_keys.is_leaving(root.modelData)
    // From its window opening until that has played. False for a window that came with its workspace.
    property bool arriving: false
    readonly property alias present: present_progress.value
    readonly property alias room: room_progress.value

    default property alias overlay: art.data
    readonly property alias art: art
    readonly property alias icon: window_icon

    // Its place among the windows still open, so one behind the "+N" moves up as soon as another closes.
    readonly property int rank: root.cell.icon_keys.entries.slice(0, root.index).filter(entry => !entry.leaving).length
    readonly property bool has_room: (!root.cell.capped || root.rank < root.cell.cap) && (!root.leaving || root.present > root.look.room_hold)
    readonly property real along: {
        const along = root.room * (root.look.glyph + root.look.icon_gap);
        return root.look.room_step > 0 ? Math.round(along / root.look.room_step) * root.look.room_step : along;
    }
    readonly property real start: root.run.starts[root.index] || 0

    x: root.run.upright ? 0 : root.start
    y: root.run.upright ? root.start : 0
    width: root.run.upright ? root.look.glyph : root.along
    height: root.run.upright ? root.along : root.look.glyph
    visible: root.room > 0

    readonly property bool cell_leaving: root.cell.leaving

    function settle_room() {
        // While the whole cell closes its icons keep the room they have. A leaving icon never gains any: as its
        // neighbours leave too, its rank falls below the cap.
        if (root.cell_leaving || (root.leaving && root.has_room)) return;
        room_progress.run(root.has_room ? 1 : 0, root.look.room_ms);
    }

    onLeavingChanged: {
        present_progress.run(root.leaving ? 0 : 1, root.look.icon_ms);
        root.settle_room();
    }
    onHas_roomChanged: root.settle_room()
    onCell_leavingChanged: root.settle_room()
    onPresentChanged: if (root.present >= 1) root.arriving = false
    Component.onCompleted: {
        room_progress.value = root.has_room ? 1 : 0;
        if (!root.look.live || !root.cell.icon_keys.live) return;
        room_progress.value = 0;
        room_progress.run(root.has_room ? 1 : 0, root.look.room_ms);
        // In a cell that is still appearing, the cell's own stages bring the icon in.
        if (root.cell.present < 1) return;
        root.arriving = true;
        present_progress.replay(root.look.icon_ms);
    }

    Progress {
        id: present_progress
        live: root.look.live
    }

    Progress {
        id: room_progress
        live: root.look.live
        easing.type: root.look.room_easing
    }

    Item {
        id: art
        width: root.look.glyph
        height: root.look.glyph

        WorkspaceIcon {
            id: window_icon
            modelData: root.modelData
            host: root.look.host
            workspace_id: root.cell.modelData.id
            glyph: root.look.glyph
            leaving: root.leaving || root.cell.leaving
        }
    }
}
