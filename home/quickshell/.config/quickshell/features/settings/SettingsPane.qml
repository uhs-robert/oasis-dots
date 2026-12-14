import QtQuick
import QtQuick.Layouts
import qs.theme
import "SettingsScale.js" as SScale
import qs.features.popups.frames

// Base of a settings section; the popup loads one and hands itself in as `popup`.
FocusScope {
    id: root

    property var popup: null
    readonly property var st: root.popup ? root.popup.st : Style
    property string footer_hint: ""
    // Every list state's hint names "j/k move"; shown_hint adds Ctrl+D/U (SettingsPopup) beside it, so sections need not.
    property bool picking: false
    property var pick_list: null
    property var pick_done: null
    readonly property string shown_hint: root.picking ? (root.pick_list && !root.pick_list.insert ? "Enter pick · j/k move · C-d/C-u half · gg/G first/last · i insert · Esc close" : "Enter pick · Up/Down or Ctrl+n/p move · C-d half down · Esc normal") : root.footer_hint.replace("j/k move", "j/k move · C-d/C-u half page")
    // A section that sets `described` shows `description` and `description_keys` for its selected or hovered item in
    // the popup's docked panel (help card).
    property bool described: false
    property string description: ""
    property string description_keys: ""
    property var search_rows: []
    property int search_cursor: -1
    // True while the popup is open with focus in the pane; typing a search keeps it so.
    readonly property bool live: !!root.popup && root.popup.is_open === true && root.popup.in_pane === true

    // A section that takes a key before the popup sees it calls this, so the key still settles an open effect.
    function settle_open_effect(): void {
        if (root.popup) root.popup.settle_open_effect();
    }

    focus: true

    function search_select(index) {
    }

    // -1 for gg, 1 for G.
    function jump(delta) {
    }

    function wrap_index(i, delta, count) {
        return count <= 0 ? 0 : ((i + delta) % count + count) % count;
    }

    function cap(text) {
        return text.charAt(0).toUpperCase() + text.slice(1);
    }

    // Opens `list` (a PickerList) over `labels`, with an image url per label when `thumbs` is given; on_pick gets the chosen index.
    function show_picker(list, title, labels, current, on_pick, thumbs) {
        list.title = title;
        list.items = labels.map((l, i) => ({ label: l, thumb: thumbs ? thumbs[i] : "" }));
        list.current = current;
        root.pick_list = list;
        root.pick_done = on_pick;
        root.picking = true;
        list.open();
    }

    function hide_picker() {
        if (!root.picking) return;
        root.picking = false;
        root.pick_list = null;
        root.pick_done = null;
        root.forceActiveFocus();
    }

    function finish_picker(index) {
        const done = root.pick_done;
        root.hide_picker();
        if (done) done(index);
    }

    onLiveChanged: if (!root.live) root.hide_picker()

    // Asks the popup to scroll `item` into view; the popup listens, so a section only emits it.
    signal reveal_request(var item)

    function focus_pane() {
        if (root.popup) root.popup.enter_pane();
    }

    ColumnLayout {
        id: description_block
        visible: root.described && !root.picking
        parent: root.popup && root.popup.description_host ? root.popup.description_host : root
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.px(10)

        Text {
            Layout.fillWidth: true
            text: root.description
            wrapMode: Text.WordWrap
            lineHeight: 1.15
            color: root.st.text_fg
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-1) + SScale.bump_of(root.popup)
        }

        // The same key badges as the footer, so keys look alike everywhere in each style.
        MenuFooter {
            Layout.fillWidth: true
            visible: root.description_keys !== ""
            text: root.description_keys
            wrap: true
            ruled: false
            follows_search: false
        }
    }
}
