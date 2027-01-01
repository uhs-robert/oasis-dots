import QtQuick
import QtQuick.Effects
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.features.popups

// An app on a bar workspace: click focuses its window, middle-click closes it, hover shows its title, dragging onto another workspace's WorkspaceDropTarget moves it; `host` is the Workspaces module.
Item {
    id: root

    // The window's address, which lets the icon outlive its window, or the toplevel itself.
    required property var modelData
    readonly property var toplevel: typeof root.modelData === "string" ? WindowState.find(root.modelData) : root.modelData
    property var host: null
    property int workspace_id: 0
    property real glyph: 16
    property real icon_opacity: 1
    // Recolours the icon to this colour when it is not transparent; the effect layer exists only while tinted.
    property color tint: "transparent"
    // Art drawn under the icon, e.g. a materia slot.
    default property alias underlay: under.data

    // Set by a look while the icon animates out, which a window moved to another workspace does alive.
    property bool leaving: false
    readonly property bool inert: root.leaving || !root.toplevel

    // The window's last known state, drawn on after it is gone.
    property string window_address: ""
    property string window_title: ""
    property string icon_source: ""
    readonly property string live_title: root.toplevel ? root.toplevel.title : ""
    readonly property string live_icon: root.toplevel ? WindowState.icon_for(root.toplevel) : ""

    // Not the handler's `active`, which stays true after a cancel until the button is let go.
    readonly property bool dragging: ghost.Drag.active

    function latch() {
        if (!root.toplevel) return;
        root.window_address = root.toplevel.address;
        root.window_title = root.live_title;
        root.icon_source = root.live_icon;
    }

    onToplevelChanged: root.latch()
    onLive_titleChanged: root.latch()
    onLive_iconChanged: root.latch()
    Component.onCompleted: root.latch()
    // A DropArea that is never told a drag over it ended refuses every later one.
    Component.onDestruction: ghost.Drag.cancel()
    onInertChanged: {
        if (!root.inert) return;
        Tooltip.hide(root);
        // Disabling the DragHandler leaves it active, so an icon revived before the release would still be dropped.
        ghost.Drag.cancel();
    }

    // Hyprland releases the button when a window opens or closes, which would drop the icon wherever the pointer is.
    // The list changes first, and a drop after the cancel does nothing.
    Connections {
        target: Hyprland.toplevels
        enabled: drag_handler.active
        function onValuesChanged() {
            ghost.Drag.cancel();
        }
    }

    width: root.glyph
    height: root.glyph

    Item {
        id: under
        anchors.fill: parent
    }

    IconImage {
        anchors.centerIn: parent
        implicitSize: root.glyph
        opacity: root.dragging ? 0.35 : root.icon_opacity
        source: root.icon_source
        layer.enabled: root.tint.a > 0
        layer.effect: MultiEffect {
            colorization: 1
            colorizationColor: root.tint
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !root.inert
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) root.host.focus_toplevel(root.workspace_id, root.window_address);
            else WindowState.close(root.window_address);
        }
    }

    DragHandler {
        id: drag_handler
        target: null
        enabled: !root.inert
        // Qt only delivers a drop through Drag.drop(); letting Drag.active fall to false would cancel the drag.
        onActiveChanged: {
            if (active) {
                Tooltip.hide(root);
                ghost.Drag.start();
            } else if (root.inert) {
                // The window went mid-drag: nothing is left to move.
                ghost.Drag.cancel();
            } else {
                ghost.Drag.drop();
            }
        }
    }

    // The icon stays in its layout; this copy follows the pointer. It sits on the bar window's root item so no clipping ancestor cuts it off.
    Item {
        id: ghost
        parent: root.Window.window ? root.Window.window.contentItem : root
        visible: root.dragging
        z: 1000
        width: root.glyph + 4
        height: width
        x: drag_handler.centroid.scenePosition.x - width / 2
        y: drag_handler.centroid.scenePosition.y - height / 2

        Drag.source: root
        Drag.keys: ["bar-window"]
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2

        IconImage {
            anchors.centerIn: parent
            implicitSize: root.glyph
            opacity: 0.9
            source: root.icon_source
        }
    }

    HoverHandler {
        enabled: !root.inert
        onHoveredChanged: {
            if (hovered && !root.dragging) Tooltip.show(root, root.window_title, root.host.name_of(root.toplevel));
            else Tooltip.hide(root);
        }
    }
}
