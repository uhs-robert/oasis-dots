import QtQuick
import Quickshell.Hyprland
import qs.theme
import qs.ui.keys
import qs.features.bar
import qs.features.popups.frames
import "../../ui/keys/KeyHints.js" as KeyHints

// The compact key hints of the submap Hyprland is in (Submap.define `hint`, sent over `submap_hints set`), on the
// focused screen, placed as the bar editor's hint bar: bottom centre, or top centre while that screen's bar is on the
// bottom, and just above the bottom bar on a screen with two bars. The window is the shared HintDrawer: with the screen frame on a plain-centre drawer on that edge, like the OSD
// (grown out of the frame, folded back on close); a screen without a frame layout keeps the floating plate. Display only:
// Hyprland's submap keeps the keyboard and the pointer passes through.
HintDrawer {
    id: root

    readonly property var hint: SubmapState.hint
    // The last hint and status line shown, so the plate keeps its content and size while a drawer folds back after the submap ends.
    property var held_hint: null
    property string held_status_text: ""
    Binding {
        target: root
        property: "held_hint"
        value: root.hint
        when: root.hint !== null
        restoreMode: Binding.RestoreNone
    }
    Binding {
        target: root
        property: "held_status_text"
        value: root.status_text
        when: root.hint !== null
        restoreMode: Binding.RestoreNone
    }
    // A second line under the submap name; empty hides it.
    readonly property string status_text: WindowTargetState.active && WindowTargetState.selected.length > 0 ? WindowTargetState.selected.length + " selected" : ""
    readonly property int gap: 18
    // Reticle draws the bar as the shared ReticleHintBar: the name as an outlined box, every key key-capped, Esc and ? as a
    // third block after the groups.
    readonly property bool reticle: Style.popup_layout === "reticle"
    // The room the plate's contents have on this screen: its width less the edge gaps and the plate's padding.
    readonly property real room: (root.screen ? root.screen.width : 1920) - 2 * root.edge_gap - 2 * root.pad_x
    // A style with a window title strip (Half-Life) heads the floating plate with it, in place of the name chip; the strip's
    // right end takes the chip's other lines.
    readonly property bool headed: !root.drawer && !root.reticle && Style.title_strip.a > 0
    readonly property string header_readout: {
        const parts = root.held_status_text !== "" ? [root.held_status_text.toUpperCase()] : [];
        // A single letter keeps its case, which says whether it takes Shift.
        for (const [key, label] of root.held_hint ? root.held_hint.footer || [] : []) {
            parts.push((key.length > 1 ? key.toUpperCase() : key) + " " + label.toUpperCase());
        }
        return parts.join(" · ");
    }
    // The name chip goes above the groups, on one line, when that saves the groups a row: on a narrow screen or with a
    // large font its column costs more than the line it takes on top.
    readonly property bool stacked: groups.fill(root.room - root.gap - mode_block.stacked_width).rows > groups.fill(root.room).rows

    // One per screen, shown on the focused one: a single window following the focus by rebinding `screen` is remapped on
    // every change, which fought the `visible` binding.
    readonly property bool focused: !!Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === root.modelData.name

    namespace: "quickshell-submap-hints"
    // Hidden while the which-key HUD SHIFT + / opens is up, which lists every key and would sit over it.
    wanted: root.hint !== null && root.focused && !SubmapState.whichkey_open && !SubmapState.hints_hidden
    floating_fallback: true

    // The plate sizes itself to its first child, so both branches sit in one item that follows the one showing.
    Item {
        anchors.centerIn: parent
        width: root.reticle ? reticle_bar.width : Math.max(generic_bar.width, header.item ? header.item.min_width - 2 * (root.pad_x - Style.frame_border_width) : 0)
        implicitHeight: root.reticle ? reticle_bar.implicitHeight : generic_bar.y + generic_bar.implicitHeight

        // Out over the plate's padding, flush inside its border.
        Loader {
            id: header
            active: root.headed
            x: Style.frame_border_width - root.pad_x
            y: Style.frame_border_width - root.pad_y
            width: parent.width - 2 * x
            height: item ? item.implicitHeight : 0
            sourceComponent: TitleStrip {
                title: root.held_hint ? root.held_hint.name : ""
                readout_value: root.header_readout
                closable: false
            }
        }

        ReticleHintBar {
            id: reticle_bar
            visible: root.reticle
            title: root.held_hint ? root.held_hint.name : ""
            groups: root.held_hint ? root.held_hint.groups : []
            footer: root.held_hint ? root.held_hint.footer || [] : []
            room: root.room
            Text {
                visible: root.held_status_text !== ""
                text: root.held_status_text
                color: Style.title_fg
                opacity: 0.7
                font.family: Style.font_family
                font.pixelSize: Style.fs(-3)
            }
        }

        Grid {
            id: generic_bar
            visible: !root.reticle
            // Under the header, as far below it as the plate's bottom edge is below the groups.
            y: header.item ? header.y + header.height + root.pad_y : 0
            anchors.horizontalCenter: parent.horizontalCenter
            columns: root.stacked || root.headed ? 1 : 2
            columnSpacing: root.gap
            rowSpacing: 10
            verticalItemAlignment: Grid.AlignVCenter
            HintModeBlock {
                id: mode_block
                visible: !root.headed
                inline: root.stacked
                title: root.held_hint ? root.held_hint.name : ""
                Text {
                    visible: root.held_status_text !== ""
                    text: root.held_status_text
                    color: Style.title_fg
                    opacity: 0.7
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-3)
                }
                // Esc and the ? that opens the full which-key list.
                Row {
                    spacing: 8
                    Repeater {
                        model: root.held_hint ? root.held_hint.footer || [] : []
                        Row {
                            id: footer_key
                            required property var modelData
                            spacing: 3
                            KeyBadge {
                                anchors.verticalCenter: parent.verticalCenter
                                key: KeyHints.with_glyphs(footer_key.modelData[0])
                                font_px: Style.fs(-3)
                                footer: true
                                bare_color: Style.title_fg
                                bare_bold: true
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: footer_key.modelData[1]
                                color: Style.title_fg
                                opacity: 0.7
                                font.family: Style.font_family
                                font.pixelSize: Style.fs(-3)
                            }
                        }
                    }
                }
            }
            HintGroups {
                id: groups
                groups: root.held_hint ? root.held_hint.groups : []
                // Wraps whole groups before the plate outgrows the screen.
                max_width: root.stacked || root.headed ? root.room : root.room - root.gap - mode_block.width
            }
        }
    }
}
