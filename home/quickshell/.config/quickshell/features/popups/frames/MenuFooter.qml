import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.styles.oasis.widgets as Oasis
import qs.styles.metroid.widgets as Metroid
import qs.ui.keys
import "../../../ui/keys/KeyHints.js" as KeyHints

// The key hint line under a popup; some styles rule it off with a dashed line.
Item {
    id: root

    readonly property var st: Style.for_item(root)

    property string text: ""
    property bool wrap: root.st.footer_wrap
    property bool centered: false
    // A centered line wraps at the footer's width instead of running on, for a hint line that can outgrow its frame.
    property bool wrap_centered: false
    // Off for a hint line inside a pane, which has its own rule and keeps showing while the popup searches.
    property bool ruled: true
    property bool follows_search: true
    // The grid popups may set their own hint size (grid_footer_size); every other popup keeps footer_size.
    readonly property bool in_grid: Style.grid && !!root.popup && ["start", "clock", "volume", "battery", "system", "bluetooth", "power"].indexOf(root.popup.popup_name) >= 0
    readonly property real footer_px: root.in_grid && Style.grid_footer_size > 0 ? Style.grid_footer_size : root.st.footer_size
    readonly property int text_px: root.footer_px > 0 ? root.footer_px : root.st.fs(-4)
    readonly property int small_px: root.footer_px > 0 ? root.footer_px : root.st.fs(-5)
    // Between hints: the Flow's own spacing, except in a wrapping centered line, where each hint carries its right gap
    // so the Flow's spacing can't also push the wrapped lines apart.
    readonly property int hint_gap: root.st.footer_separator === "" ? (root.footer_px > 0 ? Math.round(root.text_px * 1.8) : 10) : 0
    readonly property int wrapped_gap: Math.max(2, Math.round(root.text_px * 0.3))
    readonly property int line_gap: root.wrap_centered ? root.wrapped_gap : 0
    // A Flow spaces its lines as far apart as its items, so a wide hint_gap is taken back from between the lines.
    readonly property int line_excess: Math.max(0, hint.spacing - root.wrapped_gap)
    readonly property int line_count: hint.line_info.length > 0 ? hint.line_info[hint.line_info.length - 1].row + 1 : 1
    // A second line reaches down into the bottom corners, which an octagon frame cuts away.
    readonly property int corner_room: root.line_count > 1 ? Math.round(root.st.frame_octagon / 2) : 0
    readonly property bool arrows: root.st.footer_arrow !== ""
    // Tabs that show their number already teach "1-N select".
    readonly property string filtered_text: root.st.tab_keys ? root.text.split(" · ").filter(g => !/^1-\d select$/.test(g)).join(" · ") : root.text
    readonly property bool show_rule: root.ruled && root.st.footer_rule
    readonly property int rule_gap: root.show_rule ? (root.st.footer_moon ? 11 : root.st.footer_compass ? 10 : 5) : 0
    readonly property var groups: KeyHints.parse(root.filtered_text)
    // While the enclosing popup searches, its query line takes this footer's place at the same height.
    readonly property var popup: {
        for (let p = root.parent; p; p = p.parent) {
            if (p.search_popup !== undefined) return p.search_popup;
        }
        return null;
    }
    readonly property bool searching: root.follows_search && !!root.popup && root.popup.search_shown
    readonly property int match_count: root.searching ? root.popup.search_matches.length : 0
    readonly property int match_position: root.searching ? root.popup.search_matches.indexOf(root.popup.search_cursor) : -1
    // Vim-modal popups (search_starts_open) show an INSERT chip and a mode-specific hint in the query line.
    readonly property bool modal: !!root.popup && root.popup.search_starts_open

    Layout.minimumWidth: 0
    implicitWidth: hint.childrenRect.width
    implicitHeight: hint.childrenRect.height - (root.line_count - 1) * root.line_excess + root.rule_gap + root.corner_room
    clip: !root.wrap

    Loader {
        active: root.show_rule && root.st.footer_moon
        width: parent.width
        sourceComponent: Oasis.MoonRule {
            color: root.st.footer_rule_color
        }
    }

    Loader {
        active: root.show_rule && root.st.footer_compass
        width: parent.width
        sourceComponent: Metroid.CompassRule {
            color: root.st.footer_rule_color
        }
    }

    Rectangle {
        visible: root.show_rule && root.st.footer_rule_solid && !root.st.footer_moon
        width: parent.width
        height: 1
        color: root.st.footer_rule_color
    }

    Row {
        visible: root.show_rule && !root.st.footer_rule_solid && !root.st.footer_compass
        width: parent.width
        spacing: 3
        clip: true

        Repeater {
            model: root.show_rule && !root.st.footer_rule_solid && !root.st.footer_compass ? Math.max(0, Math.ceil(root.width / 7)) : 0

            Rectangle {
                width: 4
                height: 1
                color: root.st.footer_rule_color
            }
        }
    }

    Flow {
        id: hint
        opacity: root.searching ? 0 : 1
        x: root.centered && !root.wrap_centered ? Math.max(0, (root.width - childrenRect.width) / 2) : 0
        y: root.rule_gap
        width: root.wrap && (!root.centered || root.wrap_centered) ? parent.width : 100000
        spacing: root.wrap_centered ? 0 : root.hint_gap

        // Per hint, in order: its line, how far to slide it so its wrapped line is centered, and whether it ends its line
        // (then its separator is hidden, kept in the layout so hiding it never lets the next hint pull back up a line).
        readonly property var line_info: {
            const out = [];
            const items = [];
            for (let i = 0; i < hint_repeater.count; i++) {
                const it = hint_repeater.itemAt(i);
                if (!it) return out;
                items.push(it);
            }
            let start = 0;
            let row = 0;
            for (let i = 0; i < items.length; i++) {
                const last = i === items.length - 1 || items[i + 1].y !== items[i].y;
                if (!last) continue;
                const left = items[start].x;
                const right = items[i].x + items[i].width - items[i].rightPadding - items[i].separator_room;
                for (let k = start; k <= i; k++) out[k] = { shift: Math.max(-left, (root.width - (right - left)) / 2 - left), ends: k === i, row: row };
                start = i + 1;
                row++;
            }
            return out;
        }

        Repeater {
            id: hint_repeater
            model: root.groups

            Row {
                id: group
                readonly property var line: hint.line_info[group.index]
                readonly property real separator_room: separator_text.visible ? separator_text.implicitWidth + group.spacing : 0
                transform: Translate {
                    x: root.wrap_centered && group.line ? group.line.shift : 0
                    y: group.line ? -group.line.row * root.line_excess : 0
                }
                required property var modelData
                required property int index
                readonly property bool splits_separator: root.wrap || root.wrap_centered
                rightPadding: root.wrap_centered ? root.hint_gap : 0
                bottomPadding: root.line_gap
                spacing: root.footer_px > 0 && !root.arrows ? Math.round(root.text_px * 0.75) : 4

                // Styles with no drawn cap keep the bare key text, or the footer_key_bg box, they always had.
                KeyBadge {
                    id: key_badge
                    anchors.verticalCenter: parent.verticalCenter
                    key: KeyHints.with_glyphs(group.modelData.key)
                    font_px: root.text_px
                    footer: true
                    footer_box: true
                    box_height: desc_text.implicitHeight
                }

                Text {
                    visible: root.arrows && !key_badge.pad
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.st.footer_arrow
                    color: root.st.text_muted
                    font.family: root.st.font_family
                    font.pixelSize: root.small_px
                }

                Text {
                    id: desc_text
                    anchors.verticalCenter: parent.verticalCenter
                    text: KeyHints.with_glyphs(parent.modelData.desc) + (!group.splits_separator && parent.index < root.groups.length - 1 ? root.st.footer_separator : "")
                    color: root.st.footer_fg
                    font.family: root.st.font_family
                    font.pixelSize: root.text_px
                    font.italic: root.st.footer_italic
                    font.capitalization: root.st.label_caps ? Font.AllUppercase : Font.MixedCase
                    font.letterSpacing: root.st.label_spacing
                }

                // A wrapping line's separator is its own item so a line's last one can be hidden.
                Text {
                    id: separator_text
                    visible: group.splits_separator && root.st.footer_separator !== "" && group.index < root.groups.length - 1
                    opacity: group.line && group.line.ends ? 0 : 1
                    anchors.verticalCenter: parent.verticalCenter
                    // Uncentered, it sits flush against the text with its own leading spaces, as one string would.
                    leftPadding: root.wrap_centered ? 0 : -group.spacing
                    text: root.wrap_centered ? root.st.footer_separator.replace(/^\s+/, "") : root.st.footer_separator
                    color: root.st.footer_fg
                    font.family: root.st.font_family
                    font.pixelSize: root.text_px
                    font.capitalization: root.st.label_caps ? Font.AllUppercase : Font.MixedCase
                    font.letterSpacing: root.st.label_spacing
                }
            }
        }
    }

    Item {
        visible: root.searching
        y: root.rule_gap
        width: root.width
        height: query_text.implicitHeight

        Text {
            id: mode_chip
            visible: root.modal
            text: "INSERT"
            color: root.st.text_accent
            font.family: root.st.font_family
            font.pixelSize: root.text_px
            font.bold: true
        }

        Text {
            id: slash_text
            x: root.modal ? mode_chip.implicitWidth + 6 : 0
            text: "/"
            color: root.st.footer_key_bg.a > 0 ? root.st.footer_key_bg : root.st.footer_key_fg
            font.family: root.st.font_family
            font.pixelSize: root.text_px
        }

        Text {
            id: query_text
            x: slash_text.x + slash_text.implicitWidth + 2
            width: Math.min(implicitWidth, Math.max(0, status_text.x - x - 10))
            elide: Text.ElideLeft
            text: root.searching ? root.popup.search_query : ""
            color: root.st.text_fg
            font.family: root.st.font_family
            font.pixelSize: root.text_px
        }

        Rectangle {
            visible: root.searching && root.popup.search_typing
            opacity: Style.caret_phase ? 1 : 0
            x: query_text.x + query_text.width + 1
            y: 1
            width: 2
            height: Math.max(0, query_text.height - 2)
            color: root.st.caret_color
        }

        Text {
            id: status_text
            anchors.right: parent.right
            text: !root.searching ? "" : root.popup.search_query === "" ? (root.modal ? KeyHints.with_glyphs("Enter") + " apply" : "") : root.match_count === 0 ? "no match" : (root.match_position >= 0 ? root.match_position + 1 : "-") + "/" + root.match_count
            color: root.searching && root.popup.search_query !== "" && root.match_count === 0 ? Style.pal.warning : root.st.footer_fg
            font.family: root.st.font_family
            font.pixelSize: root.text_px
            font.capitalization: root.st.label_caps ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: root.st.label_spacing
        }
    }
}
