pragma ComponentBehavior: Bound
import QtQuick
import qs.core
import qs.theme
import qs.ui.effects
import qs.ui.frames
import qs.styles.ff7.widgets as Ff7
import qs.features.audio

// One media transport control, drawn in the shape of the style's key caps (the transport_shape token).
Item {
    id: root

    readonly property var st: Style.for_item(root)

    // shuffle | previous | toggle | next | loop
    property string role: "toggle"
    property bool playing: false
    // A toggle (shuffle, loop) that is on.
    property bool active: false
    // Loop is on the single track.
    property bool one: false
    property bool button_enabled: true

    readonly property bool primary: root.role === "toggle"
    readonly property bool toggles: root.role === "shuffle" || root.role === "loop"
    readonly property bool on: root.toggles && root.active
    readonly property bool off: root.toggles && !root.active
    readonly property bool pressed: mouse_area.pressed
    readonly property bool hovered: mouse_area.containsMouse

    readonly property string icon: {
        switch (root.role) {
        case "shuffle": return "\u{f049d}";
        case "previous": return "\u{f048}";
        case "next": return "\u{f051}";
        case "loop": return root.one ? "\u{f0458}" : "\u{f0456}";
        default: return root.playing ? "\u{f04c}" : "\u{f04b}";
        }
    }
    readonly property string word: {
        switch (root.role) {
        case "shuffle": return "SHUF";
        case "previous": return "PREV";
        case "next": return "NEXT";
        case "loop": return root.one ? "LOOP 1" : "LOOP";
        default: return root.playing ? "PAUSE" : "PLAY";
        }
    }
    // The popup key that does the same, printed on the hud slot.
    readonly property string key_label: ({ shuffle: "s", previous: "H", toggle: "\u{f1050}", next: "L", loop: "r" })[root.role]

    signal activated()

    implicitWidth: body.item ? body.item.implicitWidth : 0
    implicitHeight: body.item ? body.item.implicitHeight : 0
    opacity: root.button_enabled ? 1 : 0.35
    scale: root.pressed ? 0.94 : 1
    Behavior on scale {
        enabled: PowerSource.on_ac
        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
    }

    Loader {
        id: body
        anchors.centerIn: parent
        sourceComponent: {
            switch (root.st.transport_shape) {
            case "bracket": return bracket;
            case "pad": return pad;
            case "hud": return hud;
            case "corners": return corners;
            case "plate": return plate;
            case "orb": return orb;
            default: return round;
            }
        }
    }

    MouseArea {
        id: mouse_area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.button_enabled
        onClicked: {
            ThemeAudio.play("confirm");
            root.activated();
        }
    }

    Component {
        id: round

        Rectangle {
            id: disc
            readonly property int diameter: root.primary ? 44 : 32
            implicitWidth: disc.diameter
            implicitHeight: disc.diameter
            radius: root.st.transport_shape === "square" ? 0 : disc.diameter / 2
            color: root.primary
                ? (root.pressed ? Qt.darker(Style.pal.primary, 1.3) : root.hovered ? Qt.lighter(Style.pal.primary, 1.15) : Style.pal.primary)
                : (root.hovered ? Style.pal.bg_surface : "transparent")

            Text {
                anchors.centerIn: parent
                // An off loop is struck through here, where no box or lamp says it is off.
                text: root.role !== "loop" ? root.icon : root.active ? "\u{f0456}" : "\u{f0457}"
                color: root.primary ? Style.pal.bg_core : (root.active ? Style.pal.primary : Style.pal.fg)
                font.family: Style.font_family
                font.pixelSize: disc.diameter * (root.primary ? 0.42 : 0.5)
            }

            Rectangle {
                visible: root.role === "loop" && root.one
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: -1
                width: 12
                height: 12
                radius: Style.radius(6)
                color: Style.pal.primary
                border.width: 1
                border.color: Style.pal.bg_mantle

                Text {
                    anchors.centerIn: parent
                    text: "1"
                    color: Style.pal.bg_core
                    font.family: Style.font_family
                    font.pixelSize: 8
                    font.bold: true
                }
            }
        }
    }

    // A text key in square brackets: toggles are [x] check boxes and play/pause is the one inverse-video key, as a
    // curses dialog draws its default button.
    Component {
        id: bracket

        Rectangle {
            id: text_key
            // Capped by character width, not size, so five keys stay inside the column beside the art and a narrow
            // font is drawn larger.
            readonly property real max_advance: 9.6
            readonly property int fitting_px: Math.floor(text_key.max_advance * glyph.font.pixelSize / glyph.advanceWidth + 0.01)
            readonly property int text_px: Math.min(root.st.font_size, text_key.fitting_px) - (root.toggles ? 2 : 0)
            readonly property color bracket_color: root.primary ? Style.pal.bg_core : root.on ? Style.pal.primary : root.st.text_dim
            readonly property string mark: root.role === "previous" ? "|<" : root.role === "next" ? ">|" : root.playing ? "|| pause" : "|> play"

            implicitWidth: line.implicitWidth + (root.primary ? 8 : 2)
            implicitHeight: line.implicitHeight + 6
            color: root.primary
                ? (root.pressed || root.hovered ? root.st.text_strong : Style.pal.primary)
                : (root.hovered ? Style.pal.bg_surface : "transparent")

            TextMetrics {
                id: glyph
                text: "0"
                font.family: root.st.mono_font
                font.pixelSize: 100
            }

            Row {
                id: line
                anchors.centerIn: parent

                Text {
                    text: root.toggles ? "[" + (root.on ? (root.one ? "1" : "x") : " ") + "]" : root.primary ? "[ " : "["
                    color: text_key.bracket_color
                    font.family: root.st.mono_font
                    font.pixelSize: text_key.text_px
                    font.bold: root.primary
                }

                Text {
                    text: root.toggles ? root.word.split(" ")[0].toLowerCase() : text_key.mark
                    color: root.primary ? Style.pal.bg_core : root.off ? root.st.text_dim : root.st.text_strong
                    font.family: root.st.mono_font
                    font.pixelSize: text_key.text_px
                    font.bold: root.primary
                }

                Text {
                    visible: !root.toggles
                    text: root.primary ? " ]" : "]"
                    color: text_key.bracket_color
                    font.family: root.st.mono_font
                    font.pixelSize: text_key.text_px
                    font.bold: root.primary
                }
            }
        }
    }

    // The handheld's own face: the D-pad's left and right arms step tracks, A plays and pauses, and the two rubber
    // pills are the toggles, each with its word underneath as the shell prints SELECT and START.
    Component {
        id: pad

        Column {
            id: pad_button
            // Between the two middle shades: an unlit arm or pill has to show on the dark screen without reading as lit.
            readonly property color unlit: Qt.darker(root.st.shade_2, 1.9)
            readonly property var arm_rows: ["..111..", "..111..", "LL111RR", "LL111RR", "LL111RR", "..111..", "..111.."]
                .map(row => row.replace(/L/g, root.role === "previous" ? "2" : "1").replace(/R/g, root.role === "next" ? "2" : "1"))
            spacing: 5

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: sprite.width
                height: 35

                PixelSprite {
                    id: sprite
                    anchors.centerIn: parent
                    pixel: root.primary ? 5 : root.toggles ? 3 : 4
                    rows: root.primary ? ["..000..", ".01110.", "0121110", "0111110", "0111110", ".01110.", "..000.."]
                        : root.toggles ? [".00000000.", "0112222110", "0111111110", ".00000000."]
                        : pad_button.arm_rows
                    colors: {
                        const s = root.st;
                        if (root.primary) return [s.shade_0, root.pressed ? s.shade_3 : s.shade_2, s.shade_3];
                        if (root.on) return [s.shade_0, s.shade_2, s.shade_3];
                        if (root.off) return [pad_button.unlit, s.shade_0, s.shade_1];
                        return [s.shade_0, pad_button.unlit, root.pressed ? s.shade_2 : s.shade_3];
                    }
                }

                // Pause bars or the play wedge, cut into A's face.
                PixelSprite {
                    visible: root.primary
                    anchors.centerIn: parent
                    pixel: 3
                    rows: root.playing ? ["0.0", "0.0", "0.0", "0.0", "0.0"] : ["0..", "00.", "000", "00.", "0.."]
                    colors: [root.st.shade_0]
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.word
                color: root.primary || root.on || root.hovered ? root.st.shade_3 : root.st.shade_2
                font.family: root.st.title_font_family
                // The pixel font's own grid; its next sharp size does not fit five words in the column.
                font.pixelSize: 8
            }
        }
    }

    // A square HUD box, the weapon-slot shape, with the key as the slot number.
    Component {
        id: hud

        Rectangle {
            id: slot_box
            implicitWidth: root.primary ? 62 : 44
            implicitHeight: 34
            color: root.primary
                ? (root.pressed || root.hovered ? root.st.text_strong : root.st.chip_active_bg)
                : (root.on || root.hovered ? root.st.selection_bg : "transparent")
            border.width: 1
            border.color: root.primary ? root.st.chip_active_bg : root.off ? root.st.hairline_dim : root.st.selection_border

            Text {
                x: 4
                y: 1
                text: root.key_label
                color: root.primary ? root.st.chip_active_fg : root.st.key_fg
                opacity: root.off ? 0.6 : 1
                font.family: root.st.mono_font
                font.pixelSize: slot_box.height * 0.3
                font.bold: true
            }

            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: 3
                anchors.verticalCenterOffset: 1
                text: root.icon
                color: root.primary ? root.st.chip_active_fg : root.off ? root.st.text_dim : root.st.text_fg
                font.family: root.st.font_family
                font.pixelSize: slot_box.height * (root.toggles ? 0.5 : 0.44)
            }

            // A toggle that is on shows the lit pip of a selected weapon slot.
            Rectangle {
                visible: root.on
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 3
                width: 5
                height: 5
                color: root.st.text_fg
            }
        }
    }

    // A target box of corner brackets; the play key takes the lock colour a selected row has.
    Component {
        id: corners

        Item {
            id: target_box
            implicitWidth: root.primary ? 60 : 42
            implicitHeight: 34

            Rectangle {
                anchors.fill: parent
                color: root.pressed ? Qt.alpha(root.st.selection_brackets, 0.25)
                    : root.primary || root.hovered ? root.st.selection_bg
                    : root.on ? root.st.tab_active_bg : "transparent"
            }

            CornerBrackets {
                anchors.fill: parent
                inset: 0
                arm: root.primary ? 9 : 7
                thickness: root.primary ? 2 : 1
                all_corners: true
                color: root.primary ? root.st.selection_brackets : Qt.alpha(root.st.frame_border_color, root.off ? 0.3 : 0.85)
            }

            Text {
                anchors.centerIn: parent
                text: root.icon
                color: root.primary ? root.st.selection_brackets : root.off ? Qt.alpha(root.st.frame_border_color, 0.5) : root.st.text_primary
                font.family: root.st.font_family
                font.pixelSize: target_box.height * (root.toggles ? 0.5 : 0.44)
            }
        }
    }

    // The watch's lettered plates, as its confirm prompt draws them: play takes the red of a focused button and a
    // toggle lights a lamp beside its word.
    Component {
        id: plate

        Rectangle {
            id: lettered
            implicitWidth: words.implicitWidth + (root.primary ? 24 : 12)
            implicitHeight: 26
            color: root.pressed ? Qt.alpha(root.st.meter_hot, 0.35)
                : root.primary ? root.st.selection_bg
                : root.hovered ? Qt.alpha(root.st.selection_bg, 0.5) : "transparent"
            border.width: 1
            border.color: root.primary ? root.st.meter_hot : Qt.alpha(root.st.text_fg, root.off ? 0.3 : 0.6)

            Row {
                id: words
                anchors.centerIn: parent
                spacing: 4

                Rectangle {
                    visible: root.toggles
                    anchors.verticalCenter: parent.verticalCenter
                    width: 5
                    height: 5
                    color: root.on ? root.st.meter_hot : "transparent"
                    border.width: 1
                    border.color: root.on ? root.st.meter_hot : Qt.alpha(root.st.text_fg, 0.4)
                }

                Text {
                    text: root.word
                    color: root.primary ? root.st.meter_hot : root.off ? Qt.alpha(root.st.text_fg, 0.55) : root.st.text_strong
                    font.family: root.st.title_font_family
                    font.pixelSize: lettered.implicitHeight * 0.38
                    font.letterSpacing: 0.5
                }
            }
        }
    }

    // Materia: the transport is three command orbs; a toggle is a socket that holds an orb while on.
    Component {
        id: orb

        Item {
            id: materia_button
            readonly property int diameter: root.primary ? 42 : 30
            implicitWidth: materia_button.diameter
            implicitHeight: materia_button.diameter

            MateriaOrb {
                visible: !root.toggles
                anchors.fill: parent
                color: root.pressed || root.hovered ? Qt.lighter(root.st.materia.key, 1.2) : root.st.materia.key
            }

            Ff7.MateriaSlot {
                visible: root.toggles
                anchors.fill: parent
                lit: root.hovered
                color: root.on ? root.st.materia.days.green : "transparent"
            }

            Text {
                anchors.centerIn: parent
                text: root.icon
                color: root.off ? Theme.fg_dim : root.st.key_fg
                font.family: root.st.font_family
                font.pixelSize: materia_button.diameter * (root.toggles ? 0.53 : root.primary ? 0.4 : 0.43)
            }
        }
    }
}
