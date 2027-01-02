import QtQuick
import qs.theme
import qs.ui.keys
import "HintData.js" as HintData

// The hint bar's contents: a mode block on the left (mode, the bar's edge in VISUAL, the layout's sharing), then one column
// per key group with a small heading over its keys. The keys come from HintData. Reticle draws the shared ReticleHintBar
// instead: Esc, q, i and ? (the `leave` group) become its footer block after a rule.
Row {
    id: root
    property bool carrying: false
    property bool vertical: false
    // The width the bar may take, for Reticle's group wrapping: the screen less the plate's two edge gaps (24 each, as
    // HintDrawer.edge_gap) and the 28 of padding of a plate with no ring. HintBox, whose plate may have one, and the floating
    // monitor box set their own.
    property real room: Screen.width - 2 * 24 - 28
    readonly property bool reticle: Style.popup_layout === "reticle"
    readonly property var groups: HintData.groups(BarEditor.mode, root.carrying, root.vertical, BarEditor.can_forget, BarEditor.mode === "visual" ? (BarEditor.bar_compact ? "on" : "off") : BarEditor.selected_compact, BarEditor.other_bar_edge)
    // The floating monitor box titles itself; in the drawer monitor select is a mode like the others.
    property bool box_titled: false
    readonly property string mode_label: root.box_titled && BarEditor.mode === "monitor" ? "" : BarEditor.mode_label
    readonly property string edge_label: BarEditor.mode === "visual" ? BarEditor.position_edge + " edge" : BarEditor.other_bar_edge !== "" && BarEditor.mode !== "monitor" ? BarEditor.position_edge + " bar" : ""
    readonly property string state_label: BarEditor.sharing ? "shared x" + BarEditor.sharing_count : "own layout"
    spacing: 18

    ReticleHintBar {
        visible: root.reticle
        title: root.mode_label
        groups: root.groups.filter(g => g.name !== "leave")
        footer: (root.groups.find(g => g.name === "leave") || { keys: [] }).keys
        room: root.room
        footer_rule: true
        Text {
            visible: root.edge_label !== ""
            text: root.edge_label
            color: Style.title_fg
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }
        Text {
            text: root.state_label
            color: Style.title_fg
            opacity: 0.7
            font.family: Style.font_family
            font.pixelSize: Style.fs(-3)
        }
        Text {
            visible: BarEditor.notice !== ""
            text: BarEditor.notice
            color: Style.accent_color
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }
    }
    HintModeBlock {
        visible: !root.reticle && root.mode_label !== ""
        anchors.verticalCenter: parent.verticalCenter
        title: root.mode_label
        Text {
            visible: root.edge_label !== ""
            text: root.edge_label
            color: Style.title_fg
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }
        Text {
            text: root.state_label
            color: Style.title_fg
            opacity: 0.7
            font.family: Style.font_family
            font.pixelSize: Style.fs(-3)
        }
        Text {
            visible: BarEditor.notice !== ""
            text: BarEditor.notice
            color: Style.accent_color
            font.family: Style.font_family
            font.pixelSize: Style.fs(-2)
        }
    }
    HintGroups {
        visible: !root.reticle
        anchors.verticalCenter: parent.verticalCenter
        groups: root.groups
    }
}
