import QtQuick
import qs.theme
import qs.ui.effects
import qs.ui.frames
import qs.styles.neovim.widgets as Neovim
import qs.styles.goldeneye.widgets as Goldeneye
import qs.styles.gameboy.widgets

Item {
    id: root

    required property var st
    required property bool has_title
    required property string shown_title
    required property string title_value
    required property bool title_status
    required property real chip_height
    required property real frame_radius
    required property bool island_capsule
    required property real island_width
    required property real capsule_x
    required property bool dock_bottom
    required property bool rises
    required property bool device
    required property real room_side
    required property real room_top
    required property real room_bottom
    required property bool lcd
    required property var bar_square
    // The frame's drawer is the window's one border, so no float is drawn inside it; DrawerShape paints its fill.
    required property bool drawer
    readonly property real engraving_height: root.st.frame_engraving !== "" ? Math.ceil(engraving_metrics.height) + 4 : 0

    anchors.fill: parent

    Loader {
        anchors.fill: parent
        active: root.st.border_title && !root.drawer
        sourceComponent: Neovim.FloatFrame {
            st: root.st
            title: root.has_title ? root.shown_title : ""
            status: root.title_status ? root.title_value : ""
            chip_height: root.chip_height
            radius: root.frame_radius
        }
    }

    // Under a capsule the border on its side gives way, so the capsule's fill runs straight into the frame's.
    Rectangle {
        visible: root.island_capsule && !root.dock_bottom && root.st.frame_border_width > 0
        x: root.capsule_x + root.st.frame_border_width
        width: root.island_width - root.st.frame_border_width * 2
        y: root.rises ? parent.height - height : 0
        height: root.st.frame_border_width
        color: root.st.frame_shade.a > 0 && !root.rises ? root.st.frame_shade : root.st.frame_color
    }

    Loader {
        anchors.fill: parent
        active: root.device
        sourceComponent: DeviceShell {
            room_side: root.room_side
            room_top: root.room_top
            room_bottom: root.room_bottom
            bar_square: root.bar_square
        }
    }

    // The watch face: a shaded panel with static scan rows, and the engraving on the bezel below it.
    Rectangle {
        id: lcd_panel
        readonly property real edge: root.st.inset_pad + root.st.lcd_margin
        visible: root.lcd && !root.st.frame_watch
        x: lcd_panel.edge
        y: lcd_panel.edge
        width: parent.width - lcd_panel.edge * 2
        height: parent.height - lcd_panel.edge * 2 - root.engraving_height
        radius: root.st.lcd_radius
        border.width: 1
        border.color: root.st.lcd_border
        clip: true
        gradient: Gradient {
            GradientStop { position: 0; color: root.st.lcd_top }
            GradientStop { position: 1; color: root.st.lcd_bottom }
        }

        Scanlines {
            anchors.fill: parent
            color: root.st.lcd_scan
            period: 3
        }

        CornerBrackets {
            anchors.fill: parent
            color: root.st.lcd_brackets
            inset: 5
            arm: 14
            all_corners: true
        }
    }

    Loader {
        anchors.fill: parent
        active: root.st.frame_watch
        sourceComponent: Goldeneye.PopupPanel {
            st: root.st
        }
    }

    Text {
        id: engraving
        visible: root.st.frame_engraving !== ""
        x: lcd_panel.edge + 6
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.st.inset_pad + 2
        text: root.st.frame_engraving
        color: root.st.frame_border_color
        font.family: Style.title_font_family
        font.pixelSize: 9
        font.letterSpacing: 2.5
    }

    FontMetrics {
        id: engraving_metrics
        font: engraving.font
    }
}
