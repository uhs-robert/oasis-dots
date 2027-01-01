import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.core
import qs.theme
import qs.features.media
import "MediaText.js" as MediaText
import "../../ui/frames/Corners.js" as Corners

// The media pocket: a recessed plate with the album art, a play/pause button, the title and artist, and a right side
// of cava or the track position. Pure view over MediaState and MediaSettings, which a caller can override; Media.qml owns
// the clicks, and Settings > Media draws it as its preview.
Item {
    id: root

    property var player: MediaState.active
    // A MediaSample shown in place of `player`, for a preview: its levels replace cava's and its position needs no poll.
    property var sample: null
    readonly property var shown_player: root.sample || root.player
    readonly property bool playing: !!root.shown_player && root.shown_player.isPlaying
    // "cava", "position" or "hide" (the well stays, the right side goes).
    property string right_mode: "cava"
    // "inset" (pressed in, darker), "border" (island fill, thin outline) or "raised" (slightly lighter, no outline).
    property string container_style: MediaSettings.container_style
    readonly property var look: MediaSettings.container_look(root.container_style)
    property bool show_art: MediaSettings.show_art
    property bool show_button: MediaSettings.show_button
    property bool show_title: MediaSettings.show_title
    property bool show_artist: MediaSettings.show_artist
    property string text_layout: MediaSettings.text_layout
    property int max_chars: MediaSettings.max_chars
    property bool text_scroll: MediaSettings.text_scroll
    property int text_scroll_speed: MediaSettings.text_scroll_speed
    // On a side bar: art over the play/pause button, no text and no right side, each `cell` square.
    // A compact monitor: art, button and right side, no text, close to the old 120 px cava slot.
    property bool compact: false
    property bool vertical: false
    property real cell: 24
    // False while the module is off screen, so cava and the position poll are not asked for.
    property bool active: true

    signal toggle_requested()

    // A stacked title and artist need the plate's height, so the padding around them is thinner. It follows the chosen
    // layout, not this track's line count, so a track with no artist keeps the plate and centres its title.
    readonly property bool stacked: !root.vertical && !root.compact && MediaText.is_stacked(root.text_layout, root.show_title, root.show_artist)
    readonly property int pad: root.stacked ? 2 : 4
    readonly property real art_size: root.vertical ? root.cell : root.height - root.pad * 2
    readonly property var text_lines: MediaText.lines(root.shown_player ? root.shown_player.trackTitle || "" : "", root.shown_player ? root.shown_player.trackArtist || "" : "", root.show_title, root.show_artist, root.text_layout, root.shown_player ? root.shown_player.identity || "" : "")
    // A line's height over its pixel size differs per font (the GoldenEye face is much taller than most), so it is measured.
    readonly property real line_ratio: ruler.height / ruler.font.pixelSize
    FontMetrics {
        id: ruler
        font.family: root.font.family
        font.pixelSize: 20
        font.capitalization: root.font.capitalization
        font.letterSpacing: root.font.letterSpacing
    }
    // Text must fit the well's inner height, so it shrinks with it: a lone line is capped, two stacked lines share it.
    function line_size(small) {
        if (root.text_lines.length < 2) return MediaText.inline_size(root.height - root.pad * 2, root.font.pixelSize, root.line_ratio);
        const sizes = MediaText.stacked_sizes(root.height - root.pad * 2, root.font.pixelSize, root.line_ratio);
        return small ? sizes.artist : sizes.title;
    }
    readonly property bool cava_on: root.active && !root.vertical && root.right_mode === "cava"
    // The well's height in a horizontal bar `bar_height` thick: a capsule inset 5px from the bar edge above and below, like
    // the approved mockups (28px in a 40px bar). Stacked text needs the room, so it takes a 2px inset.
    function bar_fit_height(bar_height) {
        return root.stacked ? Math.max(24, Math.min(bar_height - 4, 30)) : Math.max(20, Math.min(bar_height - 10, 28));
    }
    readonly property real base_width: 170
    // The widest text line, measured even while compact hides it.
    readonly property real text_width: {
        let widest = 0;
        for (let i = 0; i < text_repeater.count; i++) {
            const line = text_repeater.itemAt(i);
            if (line) widest = Math.max(widest, line.window_width);
        }
        return widest;
    }
    // How much wider the full well is than the compact one: the text and its gap, less what the full well's minimum
    // width already reserves. Auto compact reads it, so a new title is seen while compact hides it.
    readonly property real text_span: root.text_width > 0 ? root.text_width + content.columnSpacing : 0
    readonly property real compact_extra: {
        if (root.vertical) return 0;
        const bare = content.implicitWidth - (root.compact ? 0 : root.text_span) + root.side_inset * 2;
        return Math.max(root.base_width, bare + root.text_span) - bare;
    }
    // Where the right side starts in the well's own coordinates, for the wheel: past the edge when it is not shown.
    readonly property real right_left: right.visible ? content.x + right.x : root.width + 1
    readonly property real right_width: root.right_mode === "hide" ? 0 : root.right_mode === "cava" ? 64 : 76

    implicitWidth: root.vertical ? root.cell + root.pad * 2 : Math.max(root.compact ? 0 : root.base_width, content.implicitWidth + root.side_inset * 2)
    implicitHeight: root.vertical ? root.cell * MediaSettings.vertical_cells() + (MediaSettings.vertical_cells() > 1 ? content.rowSpacing : 0) + root.pad * 2 : 24

    property font font
    font.family: Style.bar_font_family
    font.pixelSize: Style.bar_font_size
    font.capitalization: Style.bar_capitalization
    font.letterSpacing: Style.bar_letter_spacing

    // The plate takes the frame's corner profile (round, chamfer, pixel or square) through the same Corners.js the frame
    // and drawers use. With no frame it takes the Corner style where Style.corner_style_chosen; otherwise the style's own rounding decides.
    readonly property var corner_profile: Style.screen_frame_profile || (Style.corner_style_chosen ? Style.corner_profile : { corner: Style.rounded ? "round" : "square", step: 2 })
    // A round profile is the frame asking for round corners, so it rounds even where the style's own `rounded` is off; only the scale comes from the style.
    // A chamfer or pixel corner is the profile's own size.
    readonly property real corner_size: root.corner_profile.corner === "round" ? 10 * Style.corner_scale : 8
    // The contents keep clear of the plate's corners on both sides alike (MediaText.side_inset).
    readonly property real side_inset: root.vertical ? root.pad : MediaText.side_inset(root.corner_profile.corner, root.corner_size, root.pad, root.height)
    // The 1px outline is centred on the path, so the path runs half a pixel inside the item: on the edge itself the outer half
    // is clipped and the left and right outlines come out faint or missing.
    readonly property var plate_points: Corners.box_outline(root.corner_profile.corner, root.corner_size, root.corner_profile.step, root.width - 1, root.height - 1).map(p => Qt.point(p[0] + 0.5, p[1] + 0.5))

    Shape {
        id: plate
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: root.look.fill !== "none" || root.look.border !== "none"

        // The island's own fill shows through for "border"; "raised" lifts it with a pale wash.
        ShapePath {
            strokeWidth: -1
            fillColor: root.look.fill === "shadow" ? Qt.alpha(Style.pal.bg_shadow, 0.85) : root.look.fill === "wash" ? Qt.alpha(Style.pal.fg, 0.09) : "transparent"
            PathPolyline { path: root.plate_points }
        }

        // The faint shadow along the top edge that makes the inset read as pressed in.
        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                y1: 0
                y2: 4
                GradientStop { position: 0; color: root.look.top_shadow ? Qt.alpha(Style.pal.bg_shadow, 0.9) : "transparent" }
                GradientStop { position: 1; color: "transparent" }
            }
            PathPolyline { path: root.plate_points }
        }

        ShapePath {
            strokeWidth: root.look.border === "none" ? 0 : 1
            strokeColor: Qt.alpha(Style.pal.fg, root.look.border === "strong" ? 0.22 : 0.1)
            fillColor: "transparent"
            joinStyle: ShapePath.MiterJoin
            PathPolyline { path: root.plate_points }
        }
    }

    GridLayout {
        id: content
        flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
        rows: root.vertical ? -1 : 1
        columns: root.vertical ? 1 : -1
        anchors.fill: parent
        anchors.topMargin: root.pad
        anchors.bottomMargin: root.pad
        anchors.leftMargin: root.side_inset
        anchors.rightMargin: root.side_inset
        rowSpacing: 6
        columnSpacing: 6

        AlbumArt {
            visible: root.show_art
            Layout.preferredWidth: root.art_size
            Layout.preferredHeight: root.art_size
            Layout.alignment: Qt.AlignVCenter
            source: root.shown_player ? root.shown_player.trackArtUrl : ""
            has_art: !!root.shown_player && root.shown_player.trackArtUrl !== ""
            corner: 5
            glyph_size: Math.round(root.art_size * 0.55)
            shadowed: false
        }

        Rectangle {
            id: button
            visible: root.show_button
            Layout.preferredWidth: root.art_size
            Layout.preferredHeight: root.art_size
            Layout.alignment: Qt.AlignVCenter
            radius: width / 2
            color: button_area.containsMouse ? Style.pal.bg_surface : Style.pal.bg_shadow
            border.width: 1
            border.color: Qt.alpha(Style.pal.fg, 0.18)
            opacity: root.shown_player && root.shown_player.canTogglePlaying ? 1 : 0.4

            Text {
                anchors.centerIn: parent
                text: root.playing ? "\u{f04c}" : "\u{f04b}"
                color: Style.pal.fg
                font.family: Style.font_family
                font.pixelSize: Math.round(root.art_size * 0.6)
            }

            MouseArea {
                id: button_area
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.toggle_requested()
            }
        }

        Column {
            Layout.alignment: Qt.AlignVCenter
            visible: !root.vertical && !root.compact && root.text_lines.length > 0
            spacing: 0

            Repeater {
                id: text_repeater
                model: root.text_lines

                MarqueeText {
                    required property var modelData
                    full_text: modelData.text
                    max_chars: root.max_chars
                    scroll: root.text_scroll && root.active
                    speed: root.text_scroll_speed
                    color: modelData.small ? Qt.alpha(Style.bar_fg, 0.7) : Style.bar_fg
                    font.family: root.font.family
                    font.pixelSize: root.line_size(modelData.small)
                    font.capitalization: root.font.capitalization
                    font.letterSpacing: root.font.letterSpacing
                    style: Style.bar_text_style
                    style_color: Style.bar_glow_color
                }
            }
        }

        Item {
            id: right
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: root.right_width
            visible: !root.vertical && root.right_mode !== "hide"

            // The bars and their baseline share one box, centred in the plate however tall the plate is.
            Item {
                id: cava_box
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Math.min(parent.height - 4, 16)

                Rectangle {
                    visible: root.right_mode === "cava"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.alpha(Theme.theme_primary, 0.3)
                }

                CavaViewer { active: !root.sample && root.cava_on && root.playing && PowerSource.on_ac }

                CavaBars {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height
                    source: root.sample || CavaState
                    active: root.cava_on && root.playing && PowerSource.on_ac
                }
            }

            PositionLine {
                visible: root.right_mode === "position"
                player: root.shown_player
                polls: !root.sample
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                font.family: root.font.family
                font.pixelSize: Math.min(Math.max(8, root.font.pixelSize - 2), MediaText.inline_size(root.height - root.pad * 2 - 4, root.font.pixelSize, root.line_ratio))
                color: Style.bar_fg
            }
        }
    }
}
