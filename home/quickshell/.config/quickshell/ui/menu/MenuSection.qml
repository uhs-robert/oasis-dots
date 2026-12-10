import QtQuick
import qs.theme
import qs.ui.effects

Text {
    id: root

    readonly property var st: Style.for_item(root)

    property string label: ""
    // Opt-in for Settings: extra font pixels and a replacement color (transparent keeps section_fg). The defaults leave every other popup as it was.
    property int size_bump: 0
    property color fg_override: "transparent"

    width: (root.st.section_rule || root.st.section_line.a > 0 || root.st.section_fade.a > 0 || root.st.section_fold) && parent ? parent.width : undefined
    clip: root.st.section_rule
    text: root.st.section_rule ? "── " + root.label + " " + "─".repeat(160) : root.st.section_fold ? "\u25be " + root.label : root.label
    color: root.fg_override.a > 0 ? root.fg_override : root.st.section_fg
    font.family: root.st.label_font_family
    font.pixelSize: root.st.fs(-3) + root.size_bump
    font.capitalization: root.st.label_caps || root.st.caps_tracking > 0 ? Font.AllUppercase : Font.MixedCase
    font.letterSpacing: root.st.caps_tracking > 0 ? root.st.caps_tracking : root.st.label_spacing
    font.bold: root.st.caps_tracking > 0
    readonly property bool orb: root.st.materia.section !== undefined
    leftPadding: root.orb ? 15 : 0

    MateriaOrb {
        visible: root.orb
        y: root.topPadding + Math.round(root.contentHeight / 2) - 4.5
        width: 9
        height: 9
        glow: false
        color: root.orb ? root.st.materia.section : "transparent"
    }

    Text {
        visible: root.st.section_fold
        x: root.leftPadding + root.contentWidth + 6
        y: root.topPadding
        width: Math.max(0, root.width - x)
        clip: true
        text: root.st.section_fold ? "\u00b7".repeat(120) : ""
        color: root.st.text_muted
        font: root.font
    }

    Rectangle {
        visible: root.st.section_line.a > 0
        x: root.leftPadding + root.contentWidth + 8
        y: root.topPadding + Math.round(root.contentHeight / 2)
        width: Math.max(0, root.width - x)
        height: 1
        color: root.st.section_line
    }

    Rectangle {
        visible: root.st.section_fade.a > 0
        x: root.leftPadding + root.contentWidth + 8
        y: root.topPadding + Math.round(root.contentHeight / 2)
        width: Math.max(0, (root.width - x) * 0.7)
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.st.section_fade }
            GradientStop { position: 1; color: Qt.alpha(root.st.section_fade, 0) }
        }
    }
}
