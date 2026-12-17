import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.ui.effects
import qs.features.bar
import qs.features.windows

// Workspaces as lualine buffers: number and app icons, the focused one a full-height visual-bg segment with arrow edges.
Item {
    id: root

    // The Workspaces module, for its icon, name and window helpers.
    required property Item host
    property var workspaces: []
    property bool compact: false
    property int bar_height: 30

    readonly property int glyph: root.compact ? 14 : 16
    readonly property int arrow: Math.round(root.bar_height * 0.4)
    readonly property color accent: SubmapState.bar_color

    // Empty until Bar.qml tells the host its bar's edge, so nothing lands under a key no bar reads.
    readonly property string fill_key: root.host && root.host.bar_edge ? LualineState.key_of(root.host.screen_name, root.host.bar_edge) : ""

    implicitWidth: row.implicitWidth
    implicitHeight: root.bar_height

    // This is the only writer of the fills, which the chip and island cap keep reading while the lualine bar is on.
    Component.onDestruction: {
        if (root.fill_key === "") return;
        LualineState.set_first_fill(root.fill_key, Qt.rgba(0, 0, 0, 0));
        LualineState.set_last_fill(root.fill_key, Qt.rgba(0, 0, 0, 0));
    }

    Row {
        id: row
        height: root.height

        Repeater {
            id: slots
            model: root.workspaces

            Row {
                id: slot
                required property var modelData
                required property int index
                readonly property var toplevels: WindowState.windows_on(slot.modelData)
                readonly property bool empty: slot.toplevels.length === 0
                readonly property bool focused: root.host.is_focused(slot.modelData)
                readonly property bool active: root.host.is_active(slot.modelData)
                readonly property color mark: root.host.mark_color(slot.modelData)
                readonly property bool attention: root.host.is_attention(slot.modelData)
                readonly property bool lit: slot.focused || slot_hover.hovered
                readonly property color lit_fill: slot.focused ? Theme.ui_visual_bg : Qt.tint(Style.bar_side_bg, Qt.alpha(Theme.ui_visual_bg, 0.75))
                readonly property Item prev_slot: slot.index > 0 ? slots.itemAt(slot.index - 1) : null
                readonly property bool is_last: slot.index === root.workspaces.length - 1
                onIs_lastChanged: slot.publish()
                readonly property Item next_slot: slots.count > slot.index + 1 ? slots.itemAt(slot.index + 1) : null
                readonly property bool prev_lit: !!slot.prev_slot && slot.prev_slot.lit
                readonly property color next_fill: !!slot.next_slot && slot.next_slot.lit ? slot.next_slot.lit_fill : "transparent"

                onLit_fillChanged: slot.publish()
                readonly property string fill_key: root.fill_key
                onFill_keyChanged: slot.publish()
                onLitChanged: slot.publish()
                Component.onCompleted: slot.publish()
                function publish() {
                    if (root.fill_key === "") return;
                    const fill = slot.lit ? slot.lit_fill : Qt.rgba(0, 0, 0, 0);
                    if (slot.index === 0) LualineState.set_first_fill(root.fill_key, fill);
                    if (slot.is_last) LualineState.set_last_fill(root.fill_key, fill);
                }

                height: row.height
                z: slot.lit ? 1 : 0

                HoverHandler {
                    id: slot_hover
                }

                // Fixed width, so lighting a buffer never shifts the row under the pointer.
                Item {
                    visible: slot.index > 0
                    width: root.arrow + 1
                    height: slot.height

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.host.open_workspace(slot.modelData)
                    }

                    Shape {
                        visible: slot.lit && !slot.prev_lit && !Style.islands_translucent
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: -1
                            fillColor: slot.lit_fill
                            PathPolyline {
                                path: [Qt.point(0, 0), Qt.point(root.arrow + 1, 0), Qt.point(root.arrow + 1, slot.height), Qt.point(0, slot.height), Qt.point(root.arrow, slot.height / 2), Qt.point(0, 0)]
                            }
                        }
                    }

                    // Translucent, the edge with the buffer before is drawn here alone, in both buffers' colours side by
                    // side: the island leaves the buffers' area unfilled, and stacked fills would show darker. A
                    // Rectangle between two unlit buffers, since a Shape's antialiased edge at a fractional x would show.
                    Rectangle {
                        visible: Style.islands_translucent && !slot.lit && !slot.prev_lit
                        anchors.fill: parent
                        color: Style.island_fill(Style.bar_side_bg)
                    }

                    Shape {
                        visible: Style.islands_translucent && (slot.lit || slot.prev_lit)
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: -1
                            fillColor: Style.island_fill(slot.prev_lit ? slot.prev_slot.lit_fill : Style.bar_side_bg)
                            PathPolyline {
                                path: [Qt.point(0, 0), Qt.point(root.arrow, slot.height / 2), Qt.point(0, slot.height), Qt.point(0, 0)]
                            }
                        }

                        ShapePath {
                            strokeWidth: -1
                            fillColor: Style.island_fill(slot.lit ? slot.lit_fill : Style.bar_side_bg)
                            PathPolyline {
                                path: [Qt.point(0, 0), Qt.point(root.arrow + 1, 0), Qt.point(root.arrow + 1, slot.height), Qt.point(0, slot.height), Qt.point(root.arrow, slot.height / 2), Qt.point(0, 0)]
                            }
                        }
                    }
                }

                Rectangle {
                    id: buffer
                    width: content.implicitWidth + 16
                    height: slot.height
                    color: slot.lit ? Style.island_fill(slot.lit_fill) : Style.islands_translucent ? Style.island_fill(Style.bar_side_bg) : "transparent"

                    WorkspaceDropTarget {
                        anchors.fill: parent
                        z: 1
                        workspace_id: slot.modelData.id
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.host.open_workspace(slot.modelData)
                    }

                    Shape {
                        visible: slot.lit && !slot.is_last && !Style.islands_translucent
                        x: parent.width
                        width: root.arrow + 1
                        height: slot.height
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: -1
                            fillColor: slot.next_fill
                            PathRectangle { width: root.arrow + 1; height: slot.height }
                        }

                        ShapePath {
                            strokeWidth: -1
                            fillColor: slot.lit_fill
                            PathPolyline {
                                path: [Qt.point(-1, 0), Qt.point(0, 0), Qt.point(root.arrow, slot.height / 2), Qt.point(0, slot.height), Qt.point(-1, slot.height), Qt.point(-1, 0)]
                            }
                        }
                    }

                    AttentionDot {
                        visible: slot.attention
                        x: parent.width - width - 2
                        y: 3
                    }

                    Row {
                        id: content
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            rightPadding: slot.empty ? 0 : 2
                            text: root.host.label_of(slot.modelData)
                            color: slot.mark.a > 0 ? slot.mark : slot.focused ? root.accent : slot.active ? Theme.theme_primary : slot.empty ? Style.text_muted : Style.text_dim
                            font.family: Style.bar_font_family
                            font.pixelSize: Style.bar_font_size
                            font.bold: true
                        }

                        Repeater {
                            model: slot.toplevels

                            WorkspaceIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                host: root.host
                                workspace_id: slot.modelData.id
                                glyph: root.glyph
                                icon_opacity: slot.focused || slot.active ? 1 : 0.7
                                width: root.glyph + 2
                                height: root.glyph + 2
                            }
                        }
                    }
                }

            }
        }
    }
}
