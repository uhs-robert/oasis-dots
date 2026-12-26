import QtQuick
import QtQuick.Layouts
import qs.ui.menu
import qs.theme
import "SettingsScale.js" as SScale

// A setting shown as its label and current value; a click on the left or right half steps it.
MenuRow {
    id: root

    property string label: ""
    property string value_text: ""
    // Nesting depth, for a row that refines the one above it.
    property int indent: 0
    // Marks a row that leads elsewhere: its value reads bare, with a chevron at the row's right end.
    property bool chevron: false
    // The cursor came from this row and is now elsewhere in the section.
    property bool traced: false
    // Where the value starts, from the label's unindented left edge; below 0 the value sits at the row's right end.
    property real value_x: -1
    readonly property bool in_column: root.value_x >= 0
    readonly property bool hovered: mouse_area.containsMouse
    // An on/off value draws in the style's toggle_form, coloured by its state; the selected row never recolours it.
    // The leading word decides, so "On", "off" and "on (needs the screen frame)" all count; a suffix reads beside the value.
    readonly property var toggle_parts: /^(on|off)\b\s*(.*)$/i.exec(root.value_text)
    readonly property bool boxed: root.toggle_parts !== null
    readonly property string form: root.st.toggle_form
    readonly property bool is_on: root.boxed && root.toggle_parts[1].toLowerCase() === "on"
    // An inverse selection repaints the row in one ink, so there the state shows by the form alone (word, fill, filled or hollow marker).
    readonly property color state_color: root.fg(root.is_on ? root.st.toggle_on : root.selected && root.st.toggle_off_selected.a > 0 ? root.st.toggle_off_selected : root.st.toggle_off)
    readonly property string toggle_note: root.boxed ? root.toggle_parts[2].replace(/^[,\s]+/, "").replace(/^\((.*)\)$/, "$1") : ""
    // A row shows its brackets when selected, or always where the style asks for it.
    readonly property bool bracketed: root.selected || root.st.choice_brackets
    readonly property int bump: SScale.bump_of(root)
    // Unselected values lean toward the label color so they read on dark panels.
    readonly property color value_fg: {
        const c = SScale.lifted(root.st.text_dim, root.st.text_fg, 0.6);
        return Qt.rgba(c[0], c[1], c[2], c[3]);
    }

    signal stepped(int delta)

    Layout.fillWidth: true
    // Taller only where a toggle's note wraps.
    Layout.preferredHeight: Math.max(Style.px(28) + SScale.pitch_extra(root.bump), row_layout.implicitHeight + Style.px(4))
    base_radius: 6

    RowLayout {
        id: row_layout
        anchors.left: parent.left
        anchors.leftMargin: 8 + root.inset + root.indent * Style.px(14)
        anchors.right: parent.right
        anchors.rightMargin: 8 + root.key_space
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        RowLabel {
            id: row_label
            Layout.fillWidth: !root.in_column
            // The selected value's leading arrow hangs left of the column, so the value itself does not move.
            Layout.preferredWidth: root.in_column ? Math.max(0, root.value_x - root.indent * Style.px(14) - row_layout.spacing - (root.bracketed && !root.st.toggle_brackets && !root.boxed && !root.chevron ? arrow_metrics.advanceWidth("‹ ") : 0)) : -1
            elide: root.in_column ? Text.ElideRight : Text.ElideNone
            label: root.label
            color: root.fg(root.st.text_fg)
            font.family: root.st.font_family
            font.pixelSize: root.st.font_size + root.bump
        }

        // box and pill outline the state (the pill is rounded and fills more when on); brackets and glyph draw it bare.
        Rectangle {
            id: state_chip
            readonly property bool outlined: root.form === "box" || root.form === "pill"
            visible: root.boxed
            Layout.preferredWidth: chip_row.implicitWidth + Style.px(root.form === "pill" ? 16 : 10)
            Layout.preferredHeight: chip_row.implicitHeight + Style.px(4)
            radius: root.form === "pill" ? height / 2 : 0
            color: !state_chip.outlined || !root.is_on ? "transparent" : Qt.alpha(root.state_color, root.form === "pill" ? 0.28 : 0.14)
            border.width: state_chip.outlined ? 1 : 0
            border.color: root.state_color

            Row {
                id: chip_row
                anchors.centerIn: parent
                spacing: Style.px(5)

                // Drawn as a square, since the pixel fonts have no dot glyph; filled when on, an outline when off.
                Rectangle {
                    visible: root.form === "glyph"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(state_text.font.pixelSize * 0.7)
                    height: width
                    color: root.is_on ? root.state_color : "transparent"
                    border.width: 1
                    border.color: root.state_color
                }

                Text {
                    id: state_text
                    text: (root.form === "brackets" ? "[" : "") + (root.toggle_parts ? root.toggle_parts[1].toUpperCase() : "") + (root.form === "brackets" ? "]" : "")
                    color: root.state_color
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-4) + root.bump
                    font.letterSpacing: 1
                }
            }
        }

        Text {
            visible: root.boxed && root.toggle_note !== ""
            Layout.fillWidth: root.in_column
            elide: Text.ElideRight
            text: root.toggle_note
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            color: root.fg(root.st.text_dim)
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-2) + root.bump
        }

        // Keeps the box at its own width when the value column fills the rest of the row.
        Item {
            visible: root.boxed && root.in_column && root.toggle_note === ""
            Layout.fillWidth: true
        }

        Text {
            id: value_label
            visible: !root.boxed
            Layout.fillWidth: root.in_column
            // A long value (a path, a borrowed skin shared by several styles) shortens in the middle instead of running into the label.
            Layout.maximumWidth: root.in_column ? Number.POSITIVE_INFINITY : Math.max(0, Math.min(root.width * 0.65, row_layout.width - row_label.implicitWidth - row_layout.spacing))
            elide: Text.ElideMiddle
            text: root.st.toggle_brackets ? "[" + root.value_text.toUpperCase() + "]" : root.bracketed && !root.chevron ? "‹ " + root.value_text + " ›" : root.value_text
            color: root.fg(root.selected ? root.st.toggle_on : root.value_fg)
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-2) + root.bump
        }

        Text {
            visible: root.chevron
            text: root.st.row_cursor !== "" && root.st.row_cursor !== ">" ? root.st.row_cursor : "›"
            color: root.fg(root.st.text_dim)
            font.family: root.st.mono_font
            font.pixelSize: root.st.fs(-1) + root.bump
        }
    }

    Rectangle {
        visible: root.traced
        anchors.fill: parent
        color: Qt.alpha(root.st.text_muted, 0.12)

        Rectangle {
            width: 2
            height: parent.height
            color: Qt.alpha(root.st.caret_color, 0.6)
        }
    }

    Rectangle {
        visible: root.st.row_rule.a > 0
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: root.st.row_rule
    }

    FontMetrics {
        id: arrow_metrics
        font: value_label.font
    }

    MouseArea {
        id: mouse_area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: mouse => root.stepped(mouse.x < root.width / 2 ? -1 : 1)
    }
}
