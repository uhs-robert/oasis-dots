pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.gauges
import qs.ui.keys
import qs.ui.menu
import qs.features.popups.frames

// One style drawn as a tiny screen: its bar over the Volume popup's most telling part, from the style's own tokens
// with the saved Theme options, through the shared frame, title, selection, meter and key cap widgets. Those find the
// card's token set through `style_set` (Style.for_item). Nothing here may animate: sixteen of these are on screen.
Item {
    id: root

    required property string style_name
    // The drawing's own size; a larger card scales it up in quarter steps.
    readonly property real zoom: Math.max(1, Math.floor(Math.min(root.width / 200, root.height / 124) * 4) / 4)

    readonly property bool narrow: root.width / root.zoom < 170
    // Read once a turn, not bound: a palette change assigns Theme's colors one by one and rebuilds Style.styles at
    // each, which would redraw every card dozens of times.
    property var tokens: Style.chosen_tokens(root.style_name)
    readonly property var bar_set: root.card_set(root.tokens)
    // The Volume popup is a small one, so a style's `small` block applies to it, squared again as Style.small is.
    readonly property var popup_set: root.card_set(Style.squared(Object.assign({}, root.tokens, root.tokens.small)))

    // The assignment also drops the first binding.
    Component.onCompleted: root.tokens = root.tokens

    function reread() {
        root.tokens = Style.chosen_tokens(root.style_name);
    }

    Connections {
        target: Style

        function onStylesChanged() {
            Qt.callLater(root.reread);
        }

        function onTheme_valuesChanged() {
            Qt.callLater(root.reread);
        }
    }

    // The resolved set with type and ornament brought down to card size.
    function card_set(raw) {
        const s = Style.resolve(raw);
        // Pixel fonts are sharp only on their 8 px grid.
        const pixel = s.font_family === "Press Start 2P" || s.font_family === "Silkscreen";
        const base = pixel ? 8 : Math.max(8, Math.min(13, Math.round(raw.font_size * 0.62)));
        s.pixel_type = pixel;
        s.font_size = base;
        s.fs = k => pixel ? base : Math.max(base - 2, base + Math.round(k / 2));
        s.title_size = 0;
        s.title_readout_size = 0;
        s.title_spacing = s.title_spacing / 2;
        s.label_spacing = s.label_spacing / 2;
        s.frame_radius = Math.round(s.frame_radius / 2);
        s.frame_octagon = Math.min(s.frame_octagon, 8);
        // A bezel's corner marks sit 5 px inside it; the text starts past them.
        if (s.lcd_top.a > 0) s.lcd_margin = 9;
        // A shell takes height of its own, and a bezel's screen is too narrow for a two-word readout.
        if (s.device_shell) s.inset_pad = Math.min(s.inset_pad, 2);
        const words = s.title_readout.split(" ");
        if (s.lcd_top.a > 0 && words.length === 2) s.title_readout = words[0];
        if (root.narrow) s.title_readout = "";
        // Both blink with the shown style's caret; the card draws them still.
        s.cursor_glyph = s.row_cursor;
        s.row_cursor = "";
        s.title_tail = s.title_suffix.trim();
        s.title_suffix = "";
        return s;
    }

    clip: true

    Item {
        id: screen
        width: root.width / root.zoom
        height: root.height / root.zoom
        scale: root.zoom
        transformOrigin: Item.TopLeft

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.bg_surface }
                GradientStop { position: 0.7; color: Theme.bg_mantle }
            }
        }

        StyleMiniBar {
            width: parent.width
            st: root.bar_set
            narrow: root.narrow
        }

        Item {
            id: popup
            property var style_set: root.popup_set
            readonly property var st: root.popup_set
            // A handheld style's popups sit in its shell.
            readonly property bool shell: popup.st.device_shell
            x: 9
            y: 17
            width: screen.width - 18
            height: screen.height - popup.y - 4

            Rectangle {
                id: shell_body
                visible: popup.shell
                anchors.fill: parent
                readonly property bool grey: popup.st.device_model !== "color"
                color: shell_body.grey ? "#c6c4bd" : Qt.tint(Theme.theme_secondary, Qt.alpha(Theme.fg_strong, 0.1))
                radius: 5
                bottomRightRadius: 14

                Rectangle {
                    x: 7
                    y: parent.height - 6
                    width: 8
                    height: 3
                    color: "#1b1b20"

                    Rectangle {
                        x: 2.5
                        y: -2.5
                        width: 3
                        height: 8
                        color: parent.color
                    }
                }

                Repeater {
                    model: 2

                    Rectangle {
                        required property int index
                        x: shell_body.width - 24 + index * 8
                        y: shell_body.height - 6 - index * 2
                        width: 5
                        height: 5
                        radius: 2.5
                        color: shell_body.grey ? "#8c1d4f" : "#1b1b20"
                    }
                }
            }

            StyledFrame {
                id: frame
                anchors.fill: parent
                anchors.margins: popup.shell ? 3 : 0
                anchors.bottomMargin: popup.shell ? 9 : 0
                st: popup.st
                radius: popup.st.frame_radius
                clear_fill: popup.st.border_title
                clear_border: popup.st.border_title

                decor: [
                    PopupDecor {
                        st: popup.st
                        has_title: true
                        shown_title: title.shown_title
                        title_value: title.title_value
                        title_status: popup.st.title_status
                        chip_height: title.tab_height
                        frame_radius: popup.st.frame_radius
                        island_capsule: false
                        island_width: 0
                        capsule_x: 0
                        dock_bottom: false
                        rises: false
                        device: false
                        room_side: 0
                        room_top: 0
                        room_bottom: 0
                        lcd: title.lcd
                        bar_square: ({ top_left: false, top_right: false, bottom_left: false, bottom_right: false })
                    }
                ]

                Item {
                    id: content
                    anchors.fill: parent
                    readonly property real pad: popup.st.inset_pad + popup.st.lcd_margin

                    PopupTitle {
                        id: title
                        st: popup.st
                        title: "VOLUME"
                        shown_title: Style.title_text("VOLUME", popup.st) + popup.st.title_tail
                        title_value: popup.st.title_status ? "1 app" : ""
                        title_status: popup.st.title_status
                        passive: true
                        has_title: true
                        banded: popup.st.title_strip.a > 0
                        band_height: title.tab_height + 3
                        lcd: popup.st.lcd_top.a > 0
                        device_side: 0
                        device_top: 0
                        wanted: false
                        layer_item: content
                    }

                    Item {
                        id: body
                        anchors.fill: parent
                        readonly property real side: (popup.st.lcd_top.a > 0 ? 9 : 5) + content.pad
                        anchors.leftMargin: body.side
                        anchors.rightMargin: body.side
                        anchors.topMargin: content.pad + popup.st.lcd_margin + title.tab_height + (popup.st.title_strip.a > 0 ? 6 : popup.shell ? 1 : 3)
                        anchors.bottomMargin: content.pad + (popup.st.lcd_top.a > 0 ? 8 : popup.st.slant_frame ? 5 : 2)
                        // A short card drops the key row so the tile keeps its reading and meter.
                        readonly property bool tight: screen.height < 112

                        MenuRow {
                            id: tile
                            width: parent.width
                            height: parent.height - (body.tight ? 0 : key_row.height + (popup.st.selection_brackets.a > 0 ? 5 : 3))
                            selected: true
                            radius: popup.st.rounded ? Math.min(8, 3 * popup.st.corner_scale) : 0
                            clip: true

                            readonly property real lead: popup.st.hand_cursor ? 25 : popup.st.cursor_glyph !== "" ? 11 : 6

                            Text {
                                visible: !popup.st.hand_cursor && popup.st.cursor_glyph !== ""
                                x: 3
                                y: 3
                                text: popup.st.cursor_glyph
                                color: tile.fg(popup.st.caret_color)
                                font.family: popup.st.mono_font
                                font.pixelSize: popup.st.fs(-1)
                            }

                            // A short card shrinks the reading, then drops what still does not fit whole.
                            readonly property real room: tile.height - 2
                            readonly property real boxed: popup.st.pixel_border.a > 0 ? 4 : 0
                            readonly property real meter_need: meter.height + column.spacing + tile.boxed
                            readonly property int big_size: popup.st.pixel_type ? 16 : popup.st.font_size + 6
                            readonly property int small_size: popup.st.pixel_type ? 8 : popup.st.font_size + 1
                            readonly property bool big: !body.tight && big_metrics.height + tile.meter_need <= tile.room
                            readonly property real reading_height: tile.big ? big_metrics.height : small_metrics.height

                            FontMetrics {
                                id: big_metrics
                                font.family: popup.st.number_font
                                font.pixelSize: tile.big_size
                            }

                            FontMetrics {
                                id: small_metrics
                                font.family: popup.st.number_font
                                font.pixelSize: tile.small_size
                            }

                            Column {
                                id: column
                                anchors.left: parent.left
                                anchors.leftMargin: tile.lead
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                // A boxed meter draws 4 px past its own height.
                                spacing: popup.st.pixel_border.a > 0 ? 5 : 2

                                Text {
                                    id: tile_label
                                    visible: tile_label.implicitHeight + column.spacing + tile.reading_height + tile.meter_need <= tile.room
                                    text: popup.st.label_caps ? "OUTPUT" : "Output"
                                    color: tile.fg(popup.st.text_dim)
                                    font.family: popup.st.font_family
                                    font.pixelSize: popup.st.fs(-3)
                                    font.letterSpacing: popup.st.label_spacing
                                }

                                Row {
                                    visible: tile.reading_height <= tile.room
                                    spacing: 2

                                    Text {
                                        id: reading
                                        text: "55"
                                        color: tile.fg(popup.st.text_strong)
                                        font.family: popup.st.number_font
                                        font.pixelSize: tile.big ? tile.big_size : tile.small_size
                                    }

                                    Text {
                                        anchors.baseline: reading.baseline
                                        text: "%"
                                        color: tile.fg(popup.st.text_dim)
                                        font.family: popup.st.font_family
                                        font.pixelSize: popup.st.fs(-3)
                                    }
                                }

                                Meter {
                                    id: meter
                                    visible: tile.reading_height + tile.meter_need <= tile.room
                                    width: parent.width
                                    implicitHeight: popup.st.meter_art.volume ? 8 : Math.max(3, Math.min(6, popup.st.meter_height || 5))
                                    height: implicitHeight
                                    art_key: "volume"
                                    segment_count: popup.st.meter_art.volume ? 10 : 16
                                    value: 0.55
                                    // A boxed meter keeps its own track, which the inverse tile would fill with the lit colour.
                                    on_selection: popup.st.pixel_border.a === 0
                                }
                            }
                        }

                        Item {
                            id: key_row
                            visible: !body.tight
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: key_badge.height

                            Text {
                                x: 2
                                anchors.verticalCenter: parent.verticalCenter
                                text: popup.st.label_caps ? "MUSIC" : "Music"
                                color: popup.st.text_fg
                                font.family: popup.st.font_family
                                font.pixelSize: popup.st.font_size
                                font.letterSpacing: popup.st.label_spacing
                            }

                            KeyBadge {
                                id: key_badge
                                anchors.right: parent.right
                                key: "M"
                                font_px: popup.st.font_size - (popup.st.pixel_type ? 0 : 1)
                                // KeyBadge rounds a plain cap by the shown style's corners.
                                radius: retro ? Math.min(look.round, height / 2) : popup.st.key_round ? height / 2 : popup.st.rounded ? 3 : 0
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(Theme.fg_muted, 0.45)
    }
}
