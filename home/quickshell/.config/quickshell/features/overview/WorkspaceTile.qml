pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.ui
import qs.ui.effects
import qs.ui.frames
import qs.theme
import qs.features.windows
import qs.styles.reticle.widgets
import "Layout.js" as Layout

// One workspace as a small monitor: its windows at their real places, scaled into the tile.
Item {
    id: root

    property var entry: null
    property bool selected: false
    property string selected_address: ""
    // Carried windows (address -> true), the first one's toplevel for the drop icon, and how many there are.
    property var picked: ({})
    property var picked_toplevel: null
    property int picked_count: 0
    // Marked windows: address -> 1-based mark number.
    property var marks: ({})
    property string swap_address: ""
    property bool drop_target: false
    // Voice numbers: address -> number, drawn on every window while show_numbers is on.
    property var numbers: ({})
    property bool show_numbers: false
    // Addresses kept bright by the filter; null while nothing is typed.
    property var matches: null
    // Windows capture continuously; otherwise each shows one frame taken as it appears.
    property bool live: false
    property int live_cap: 6
    property bool shown: true

    readonly property bool is_new: !!root.entry && root.entry.is_new
    readonly property var windows: root.entry ? root.entry.windows : []
    // address -> { info, order }; delegates live per address so thumbnails outlive rebuilt entries.
    readonly property var window_map: {
        const out = {};
        root.windows.forEach((w, i) => out[w.address] = { info: w, order: i });
        return out;
    }

    onWindowsChanged: Layout.sync_keys(slots, root.windows.map(w => w.address))
    Component.onCompleted: Layout.sync_keys(slots, root.windows.map(w => w.address))

    ListModel {
        id: slots
    }
    readonly property int text_style: Style.glow ? Text.Outline : Style.text_shadow.a > 0 ? Text.Raised : Text.Normal
    readonly property color text_glow: Style.glow ? Qt.alpha(Theme.theme_primary, 0.3) : Style.text_shadow
    // nf-fa-window_maximize, in the Nerd Font symbols face the bar already uses for glyphs.
    readonly property string window_glyph: "\uf2d0"
    // Voice mode reads a workspace as "WS 3"; special workspaces keep their name.
    readonly property string label: {
        const name = root.entry ? root.entry.name : "";
        if (root.is_new) return "+ " + name;
        return root.show_numbers && /^\d+$/.test(name) ? "WS " + name : name;
    }
    // Game Boy's caret is the crust shade (Color) or a tint of it (Original), so the selected chip's dark text would
    // vanish on its fill; below this lightness gap it takes the style's inverse selection pair instead.
    readonly property bool chip_low_contrast: Math.abs(Style.caret_color.hslLightness - Theme.bg_crust.hslLightness) < 0.3
    readonly property color chip_fill: root.chip_low_contrast ? Style.selection_bg : Style.caret_color
    readonly property color chip_text: root.chip_low_contrast ? Style.selection_fg : Theme.bg_crust
    // The reticle skin draws the tile as a memory-card slot with outlined windows; every gate below keeps today's look otherwise.
    readonly property bool reticle: Style.overview_skin === "reticle"
    // A workspace given a real name; plain numbers and special workspaces already read in the label row.
    readonly property bool named: !!root.entry && !root.is_new && !/^\d+$/.test(root.entry.name) && !String(root.entry.key || "").startsWith("sp:")
    readonly property real label_px: Math.max(9, Math.min(Style.fs(-3), root.height * 0.16))

    signal window_clicked(string address)
    signal tile_clicked()

    Rectangle {
        visible: !root.reticle
        anchors.fill: parent
        radius: Style.radius(6)
        color: root.is_new ? "transparent" : root.selected ? Qt.tint(Theme.bg_crust, Qt.alpha(Style.caret_color, 0.08)) : Theme.bg_crust
        border.width: root.is_new ? 0 : root.selected ? 2 : 1
        border.color: root.drop_target ? Style.text_accent : root.selected ? Style.caret_color : Theme.ui_border
    }

    Dither {
        visible: !root.reticle && !root.is_new && color.a > 0
        anchors.fill: parent
        anchors.margins: 1
        color: Style.dither
        radius: Style.radius(6)
        top_radius: Style.radius(6)
    }

    DashedOutline {
        visible: !root.reticle && root.is_new
        anchors.fill: parent
        color: root.drop_target ? Style.text_accent : root.selected ? Style.caret_color : Theme.ui_border
    }

    // CardSlot's dashed edge carries no selection cue, so the empty slot gets the accent edge here. It sits behind the
    // card so an opaque selection fill cannot cover the labels, and an inverse style keeps only the edge.
    Rectangle {
        visible: root.reticle && root.is_new && (root.selected || root.drop_target)
        anchors.fill: parent
        color: Style.selection_inverse ? "transparent" : Style.selection_bg
        border.width: 1
        border.color: Style.text_accent
    }

    // The header parts that leave the windows at least px(24): the name row goes first, then the mark and the window
    // count, then the label. The text heights are measured so the gate follows font_size.
    TextMetrics {
        id: state_row
        font.family: Style.number_font
        font.pixelSize: Style.fs(-5)
        text: "Ag"
    }
    TextMetrics {
        id: mark_row
        font.family: Style.font_family
        font.pixelSize: Style.fs(-2)
        text: "Ag"
    }
    TextMetrics {
        id: name_row
        font.family: Style.title_font_family
        font.pixelSize: Style.fs(root.is_new ? 0 : 1)
        text: "Ag"
    }
    readonly property var header: Layout.header_parts(root.height, {
        margin: 2 * Style.px(7),
        gap: Style.px(2),
        row_h: state_row.height,
        row_mark_h: Math.max(state_row.height, mark_row.height),
        name_h: name_row.height,
        floor: Style.px(24),
        want_name: root.is_new || root.named,
        want_mark: !root.is_new,
        want_count: !root.is_new
    })

    CardSlot {
        id: card
        visible: root.reticle
        anchors.fill: parent
        clip: true
        label: !root.entry || !root.header.label ? "" : root.header.count ? root.label + " \u00b7 " + root.windows.length + " WIN" : root.label
        mark: !root.header.mark ? "" : root.entry && root.entry.shown_on_monitor ? "\u25a0" : "\u25a1"
        name: !root.header.name ? "" : root.is_new ? "NEW" : root.entry.name
        selected: root.selected && !root.is_new
        dashed: root.is_new
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.tile_clicked()
    }

    Item {
        id: canvas
        // The windows are not CardSlot content: its own MouseArea would sit over them. The canvas follows the card's
        // content box by position instead. The extra reads re-run the binding when the card lays out.
        readonly property point content_at: root.reticle ? (card.content_box.x + card.content_box.y + card.width + card.height, card.content_box.mapToItem(root, 0, 0)) : Qt.point(2, 2)
        x: canvas.content_at.x
        y: canvas.content_at.y
        width: root.reticle ? card.content_box.width : root.width - 4
        height: root.reticle ? card.content_box.height : root.height - 4
        clip: true

        Repeater {
            model: slots

            Rectangle {
                id: win
                required property string key
                readonly property var slot: root.window_map[win.key] || ({ info: { address: win.key, toplevel: null, rx: 0, ry: 0, rw: 0, rh: 0, floating: false }, order: 0 })
                readonly property var modelData: win.slot.info
                readonly property int index: win.slot.order
                readonly property bool is_selected: root.selected && win.modelData.address === root.selected_address
                readonly property bool is_picked: !!root.picked[win.modelData.address]
                readonly property int mark: root.marks[win.modelData.address] || 0
                readonly property int voice_n: root.numbers[win.modelData.address] || 0
                readonly property bool is_swap: win.modelData.address === root.swap_address
                readonly property bool dimmed: root.matches !== null && !root.matches[win.modelData.address]

                x: win.modelData.rx * canvas.width
                y: win.modelData.ry * canvas.height
                width: Math.max(4, win.modelData.rw * canvas.width)
                height: Math.max(4, win.modelData.rh * canvas.height)
                z: win.is_selected ? 100 : win.modelData.floating ? 50 + win.index : win.index
                color: root.reticle ? "transparent" : Theme.bg_surface
                radius: root.reticle ? 0 : Style.radius(3)
                border.width: root.reticle ? 0 : win.is_selected || win.mark > 0 || win.is_swap ? 2 : 1
                border.color: win.is_picked || win.is_swap || (win.mark > 0 && !win.is_selected) ? Style.text_accent : win.is_selected ? Style.caret_color : Qt.alpha(Theme.ui_border, 0.8)
                opacity: root.reticle ? 1 : win.is_picked ? 0.45 : win.dimmed ? 0.2 : 1
                clip: true

                OverviewWindow {
                    visible: root.reticle
                    anchors.fill: parent
                    label: win.modelData.label || ""
                    selected: win.is_selected
                    workspace_selected: root.selected
                    picked: win.is_picked
                    swap: win.is_swap
                    dimmed: win.dimmed
                    mark: win.mark
                    voice_n: win.voice_n
                    show_numbers: root.show_numbers
                    toplevel: win.modelData.toplevel
                    icon_source: WindowState.icon_for(win.modelData.toplevel)
                    thumb_active: root.shown
                    thumb_live: root.live && win.index < root.live_cap
                }

                WindowThumbnail {
                    visible: !root.reticle
                    anchors.fill: parent
                    anchors.margins: win.border.width
                    toplevel: win.modelData.toplevel
                    icon_source: WindowState.icon_for(win.modelData.toplevel)
                    tint: Style.overview_skin === "goldeneye" && !win.is_selected
                    active: root.shown
                    live: root.live && win.index < root.live_cap
                    icon_size: Math.min(width, height) * 0.45
                }

                CornerBrackets {
                    anchors.fill: parent
                    visible: !root.reticle && win.is_selected && color.a > 0
                    color: Style.selection_brackets
                    inset: 2
                    arm: Math.min(10, win.width / 4)
                    all_corners: true
                }

                DashedOutline {
                    visible: !root.reticle && win.is_swap
                    anchors.fill: parent
                    anchors.margins: 4
                    color: Style.text_accent
                }

                Rectangle {
                    visible: !root.reticle && win.is_swap && win.height >= 20
                    anchors.centerIn: parent
                    width: swap_text.implicitWidth + 10
                    height: swap_text.implicitHeight + 2
                    radius: Style.radius(3)
                    color: Style.text_accent

                    Text {
                        id: swap_text
                        anchors.centerIn: parent
                        text: "SWAP"
                        color: Theme.bg_crust
                        font.family: Style.font_family
                        font.pixelSize: root.label_px
                        font.bold: true
                    }
                }

                // Bottom left: the workspace label chip sits at the tile's top left and the mark check at the window's top right.
                // The text shrinks with the window so a small window or a two-digit number is never cut off at its edges.
                Rectangle {
                    // Glyph and digits are laid out as one run of characters, the glyph counted as one wide character.
                    readonly property real number_px: Math.max(7, Math.min(root.label_px, win.height * 0.28, (win.width - 10) / (0.75 * (number_text.text.length + 1.5))))
                    visible: !root.reticle && root.show_numbers && win.voice_n > 0 && win.height >= 10 && win.width >= 12
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.margins: 3
                    width: Math.max(height, number_row.implicitWidth + 6)
                    height: number_row.implicitHeight + 2
                    radius: Style.radius(3)
                    color: Theme.bg_crust
                    border.width: 1
                    border.color: Style.text_accent

                    Row {
                        id: number_row
                        anchors.centerIn: parent
                        spacing: 2

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.window_glyph
                            color: Style.text_accent
                            font.family: "Symbols Nerd Font"
                            font.pixelSize: parent.parent.number_px
                        }

                        Text {
                            id: number_text
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(win.voice_n)
                            color: Style.text_accent
                            font.family: Style.font_family
                            font.pixelSize: parent.parent.number_px
                            font.bold: true
                        }
                    }
                }

                // While voice numbers show, the check stands alone: the mark order would be a second number on the window.
                Rectangle {
                    visible: !root.reticle && win.mark > 0 && win.height >= 16
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 3
                    width: Math.max(height, mark_text.implicitWidth + 8)
                    height: mark_text.implicitHeight + 2
                    radius: Style.radius(height / 2)
                    color: Style.text_accent

                    Text {
                        id: mark_text
                        anchors.centerIn: parent
                        text: "\u2713" + (root.show_numbers ? "" : win.mark)
                        color: Theme.bg_crust
                        font.family: Style.font_family
                        font.pixelSize: Math.min(root.label_px, win.height * 0.28)
                        font.bold: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.window_clicked(win.modelData.address)
                }
            }
        }
    }

    Rectangle {
        id: label_chip
        x: 4
        y: 4
        width: label_text.implicitWidth + 10
        height: label_text.implicitHeight + 2
        radius: Style.radius(3)
        visible: !root.reticle && root.height >= 28
        color: root.selected ? root.chip_fill : Qt.alpha(Theme.bg_crust, 0.85)

        Text {
            id: label_text
            anchors.centerIn: parent
            text: root.label
            color: root.selected ? root.chip_text : root.entry && root.entry.focused ? Style.text_accent : root.entry && root.entry.shown_on_monitor ? Style.text_primary : Style.text_muted
            font.family: Style.font_family
            font.pixelSize: root.label_px
            font.bold: true
            style: root.selected ? Text.Normal : root.text_style
            styleColor: root.text_glow
        }
    }

    // The window being carried, shown where it would land.
    OverviewWindow {
        visible: root.reticle && root.drop_target && !!root.picked_toplevel
        anchors.centerIn: parent
        width: Math.min(canvas.width * 0.5, Style.px(120))
        height: Math.min(canvas.height * 0.5, Style.px(80))
        ghost: true
        label: root.picked_toplevel ? WindowState.short_class(root.picked_toplevel) : ""

        Rectangle {
            visible: root.picked_count > 1
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Style.px(4)
            width: Math.max(height, ghost_count.implicitWidth + Style.px(6))
            height: ghost_count.implicitHeight + Style.px(2)
            color: Style.pal.bg_crust
            border.width: 1
            border.color: Style.text_accent

            Text {
                id: ghost_count
                anchors.centerIn: parent
                text: String(root.picked_count)
                color: Style.text_accent
                font.family: Style.number_font
                font.pixelSize: Style.fs(-5)
            }
        }
    }

    IconImage {
        visible: !root.reticle && root.drop_target && !!root.picked_toplevel
        anchors.centerIn: parent
        implicitSize: Math.min(root.width, root.height) * 0.35
        opacity: 0.8
        asynchronous: true
        source: root.picked_toplevel ? WindowState.icon_for(root.picked_toplevel) : ""

        Rectangle {
            visible: root.picked_count > 1
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: Math.max(height, count_text.implicitWidth + 8)
            height: count_text.implicitHeight + 2
            radius: Style.radius(height / 2)
            color: Style.text_accent

            Text {
                id: count_text
                anchors.centerIn: parent
                text: String(root.picked_count)
                color: Theme.bg_crust
                font.family: Style.font_family
                font.pixelSize: root.label_px
                font.bold: true
            }
        }
    }
}
