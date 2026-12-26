pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.theme
import "../../ui/frames/IslandOutlines.js" as Outlines

// A style's bar at card size: workspaces, clock and a volume reading in the style's island shape. Island.qml reads the
// shown style throughout, so this draws the outlines itself.
Item {
    id: root

    required property var st
    // A card too narrow for the date beside the other islands.
    property bool narrow: false

    readonly property string shape: root.st.bar_lualine ? "lualine" : root.st.bar_island_shape
    readonly property bool strip: (Style.island_shape_kits[root.shape] || {}).strip === true
    readonly property bool lualine: root.shape === "lualine"
    readonly property color edge: root.st.bar_border_width > 0 ? root.st.bar_border_color : "transparent"
    readonly property color clock_fg: root.st.bar_clock_fg.a > 0 ? root.st.bar_clock_fg : root.st.bar_fg

    implicitHeight: 15

    // Style.island_fill at this style's own Island opacity, not the shown style's.
    function faded(c) {
        return Qt.alpha(c, Qt.color(c).a * root.st.bar_island_opacity);
    }

    component Plate: Item {
        id: plate
        property color fill: root.st.bar_side_bg
        property bool cap_left: true
        property bool cap_right: true

        readonly property bool boxed: root.shape === "capsule" || root.shape === "window"
        readonly property var points: {
            const w = plate.width, h = plate.height;
            if (root.shape === "slant") return [[0, 0], [w, 0], [w - (plate.cap_right ? 7 : 0), h], [plate.cap_left ? 7 : 0, h], [0, 0]];
            const cut = Outlines.has(root.shape) ? root.shape : "chamfer";
            const reach = Outlines.has(root.shape) ? Math.min(Outlines.cap_width(cut, h), 8) : 4;
            return Outlines.fill_path(Outlines.rim_path(cut, w, h, reach, plate.cap_left, plate.cap_right), w, plate.cap_left, plate.cap_right);
        }
        readonly property bool stroke_only: Outlines.stroke_only(root.shape)

        Shape {
            anchors.fill: parent
            visible: !plate.boxed && !root.strip && !plate.stroke_only
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: root.edge.a > 0 ? 1 : -1
                strokeColor: root.edge
                fillColor: root.faded(plate.fill)
                PathPolyline { path: plate.points.map(p => Qt.point(p[0], p[1])) }
            }
        }

        Rectangle {
            visible: plate.boxed
            anchors.fill: parent
            anchors.topMargin: 1
            radius: root.shape === "capsule" ? height / 2 : 0
            color: root.faded(plate.fill)
            border.width: root.shape === "window" ? 2 : root.st.bar_border_width > 0 ? 1 : 0
            border.color: root.edge
        }

        Repeater {
            model: root.shape === "brackets" ? Outlines.bracket_paths(plate.width, plate.height, Outlines.bracket_arm(plate.height), 1) : []

            Shape {
                id: bracket
                required property var modelData

                ShapePath {
                    strokeWidth: 1
                    strokeColor: root.edge
                    fillColor: "transparent"
                    PathPolyline { path: bracket.modelData.map(p => Qt.point(p[0], p[1])) }
                }
            }
        }

        Rectangle {
            visible: root.shape === "underline"
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2
            color: root.edge
        }
    }

    component Label: Text {
        color: root.st.bar_fg
        font.family: root.st.bar_font_family || root.st.font_family
        font.pixelSize: root.st.font_size - (root.st.pixel_type ? 0 : 1)
    }

    // One strip across the bar in place of the islands. Lualine's stops short of the two blocks, so that translucent
    // fills do not stack.
    Rectangle {
        visible: root.strip || root.lualine
        x: root.lualine ? mode_block.width : 0
        width: parent.width - x - (root.lualine ? time_block.width : 0)
        height: root.height - 1
        color: root.faded(root.st.bar_side_bg)

        Rectangle {
            visible: root.strip
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: root.st.bar_border_color
        }
    }

    Plate {
        id: left
        visible: !root.lualine
        width: workspaces.width + 18
        height: root.height
        cap_left: false

        Row {
            id: workspaces
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Repeater {
                model: 3

                Rectangle {
                    required property int index
                    readonly property bool on: index === 0
                    width: 5
                    height: 5
                    radius: root.st.bar_rounded ? 2.5 : 0
                    rotation: root.st.bar_workspace_diamond ? 45 : 0
                    color: on ? root.st.bar_workspace_focused : root.st.bar_workspace_idle
                    border.width: !on && root.st.bar_workspace_idle.a === 0 ? 1 : 0
                    border.color: root.st.bar_fg
                }
            }
        }
    }

    Plate {
        visible: !root.lualine
        anchors.horizontalCenter: parent.horizontalCenter
        width: clock.width + 24
        height: root.height
        fill: root.st.bar_center_bg

        // A strip style boxes its clock.
        Rectangle {
            visible: root.strip
            anchors.fill: clock
            anchors.margins: -2
            anchors.leftMargin: -6
            anchors.rightMargin: -6
            color: "transparent"
            border.width: 1
            border.color: root.st.bar_border_color
        }

        Row {
            id: clock
            anchors.centerIn: parent
            spacing: 4

            Label {
                text: "9:41"
                color: root.clock_fg
                font.bold: true
            }

            Label {
                visible: !root.narrow
                text: "Fri 25"
                opacity: 0.75
            }
        }
    }

    Plate {
        visible: !root.lualine
        anchors.right: parent.right
        width: volume.width + 18
        height: root.height
        cap_right: false

        Label {
            id: volume
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: "55%"
        }
    }

    // Lualine's sections: the mode block at one end, the clock block at the other.
    Item {
        visible: root.lualine
        width: parent.width
        height: root.height - 1

        Rectangle {
            id: mode_block
            width: mode.width + 10
            height: parent.height
            color: root.faded(root.st.bar_workspace_focused)

            Label {
                id: mode
                anchors.centerIn: parent
                text: "N"
                color: Theme.bg_crust
                font.bold: true
            }
        }

        Rectangle {
            id: time_block
            anchors.right: parent.right
            width: time.width + 10
            height: parent.height
            color: root.faded(root.st.bar_workspace_focused)

            Label {
                id: time
                anchors.centerIn: parent
                text: "9:41"
                color: Theme.bg_crust
                font.bold: true
            }
        }

        Label {
            anchors.right: time_block.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: "55%"
        }
    }
}
