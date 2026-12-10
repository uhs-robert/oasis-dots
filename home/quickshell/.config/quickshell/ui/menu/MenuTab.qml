import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.effects
import qs.ui.keys

// A tab or sub-view chip; tabs fill their row, chips size to the label.
Rectangle {
    id: root

    readonly property var st: Style.for_item(root)

    property string label: ""
    property bool active: false
    property int font_size: root.st.fs(-2)
    property real base_radius: 4
    // The tab's 1-9 jump key, drawn as a badge by styles that show keys.
    property string key: ""
    // A count box beside the label, drawn with its own color (an alert count); 0 draws nothing.
    property int badge_count: 0
    property color badge_color: "transparent"

    readonly property bool is_chip: !root.Layout.fillWidth
    // A counted tab shows its count box instead of the key number.
    readonly property bool show_key: root.st.tab_keys && !root.is_chip && root.key !== "" && root.badge_count <= 0
    readonly property real key_space: root.show_key ? key_badge.width + 6 : 0
    readonly property bool bracketed: root.active && !root.is_chip && root.st.tab_brackets.a > 0
    readonly property real bracket_space: root.bracketed ? open_bracket.implicitWidth * 2 + 4 : 0
    readonly property real hand_space: root.active && root.st.hand_cursor ? 20 : 0
    readonly property real badge_space: root.badge_count > 0 ? badge_box.width + 6 : 0
    signal clicked()

    // Filling tabs share their row evenly, so they must not ask for the label's width.
    implicitWidth: root.is_chip ? label_text.implicitWidth + 20 + root.hand_space : 0
    implicitHeight: Style.px(24)
    radius: root.is_chip && root.st.pill_chips ? height / 2 : Style.radius(root.base_radius)
    readonly property bool outlined: root.st.tab_outline.a > 0
    border.width: root.is_chip && (root.st.pill_chips || root.outlined) ? 1 : !root.is_chip && root.outlined ? 1 : 0
    border.color: root.badge_count > 0 ? root.badge_color : root.is_chip ? (root.active ? (root.st.chip_active_border.a > 0 ? root.st.chip_active_border : root.st.chip_active_bg) : root.st.chip_border) : root.active && root.st.selection_border.a > 0 ? root.st.selection_border : root.st.tab_outline
    readonly property color fill: !root.active ? (root.is_chip ? root.st.chip_bg : root.st.tab_bg) : root.is_chip ? root.st.chip_active_bg : root.st.tab_active_bg
    color: root.fill

    Rectangle {
        visible: root.active && root.st.tab_active_shade.a > 0
        anchors.fill: parent
        radius: root.radius
        gradient: Gradient {
            GradientStop { position: 0; color: root.st.tab_active_shade }
            GradientStop { position: 1; color: root.fill }
        }

        Sheen {
            color_top: root.st.sheen
            corner: parent.radius
        }
    }

    KeyBadge {
        id: key_badge
        visible: root.show_key
        anchors.right: label_text.left
        anchors.rightMargin: 6 + root.bracket_space / 2
        anchors.verticalCenter: parent.verticalCenter
        key: root.key
        on_fill: root.active
        plain: root.st.tab_key_plain
    }

    Text {
        id: label_text
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: (root.key_space + root.hand_space - root.badge_space) / 2
        width: Math.min(implicitWidth, parent.width - 8 - root.key_space - root.bracket_space - root.hand_space - root.badge_space)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.st.chip_brackets && root.is_chip ? (root.active ? "[" + root.label + "]" : " " + root.label + " ") : root.label
        color: root.badge_count > 0 ? root.badge_color : !root.active ? root.st.tab_fg : root.is_chip ? root.st.chip_active_fg : root.st.tab_active_fg
        font.bold: root.active
        font.family: root.st.label_font_family
        font.pixelSize: root.font_size
        font.capitalization: root.st.tab_caps || root.st.caps_tracking > 0 ? Font.AllUppercase : Font.MixedCase
        font.letterSpacing: root.st.caps_tracking > 0 ? root.st.caps_tracking * (root.is_chip ? 0.3 : 1) : root.st.tab_caps ? root.st.label_spacing : 0
    }

    Rectangle {
        id: badge_box
        visible: root.badge_count > 0
        anchors.left: label_text.right
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(height, badge_text.implicitWidth + 6)
        height: badge_text.implicitHeight + 2
        color: "transparent"
        border.width: 1
        border.color: root.badge_color

        Text {
            id: badge_text
            anchors.centerIn: parent
            text: root.badge_count
            color: root.badge_color
            font.family: root.st.label_font_family
            font.pixelSize: Math.max(8, root.font_size - 2)
        }
    }

    HandCursor {
        visible: root.hand_space > 0
        anchors.right: root.show_key ? key_badge.left : label_text.left
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 10
    }

    Text {
        id: open_bracket
        visible: root.bracketed
        anchors.right: label_text.left
        anchors.rightMargin: 2
        anchors.verticalCenter: label_text.verticalCenter
        text: "["
        color: root.st.tab_brackets
        font: label_text.font
    }

    Text {
        visible: root.bracketed
        anchors.left: label_text.right
        anchors.leftMargin: 2
        anchors.verticalCenter: label_text.verticalCenter
        text: "]"
        color: root.st.tab_brackets
        font: label_text.font
    }

    Rectangle {
        visible: !root.is_chip && root.st.tab_rule.a > 0
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: root.st.tab_rule
    }

    Rectangle {
        visible: root.active && !root.is_chip && root.st.tab_underline.a > 0
        anchors.bottom: parent.bottom
        width: parent.width
        height: root.st.hairline.a > 0 && !root.outlined ? 1 : 2
        color: root.st.tab_underline
    }

    // A dash under the label in a tab well, else a bar down the left edge.
    Rectangle {
        readonly property bool dash: root.st.tab_well.a > 0
        visible: root.active && !root.is_chip && root.st.tab_marker.a > 0
        x: dash ? (parent.width - width) / 2 : 0
        y: dash ? parent.height - height - 2 : 0
        width: dash ? 16 : 2
        height: dash ? 2 : parent.height
        radius: dash ? 1 : 0
        color: root.st.tab_marker
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
