import QtQuick
import qs.theme
import qs.ui.menu
import qs.ui.keys
import qs.styles.metroid.widgets as Metroid
import qs.features.popups
import qs.features.audio
import "../../../ui/keys/KeyHints.js" as KeyHints

// A popup's full key list, drawn over its content at the same size.
Item {
    id: root

    readonly property var st: Style.for_item(root)

    property string text: ""
    property int tab_count: 0
    property bool has_views: false
    property bool searchable: false
    // Replaces the popup's General list outside a Popup; Esc then goes back and q emits close_requested.
    property var general: null
    // Off outside popups (the screenshot selector): no popup keys listed, and q/Esc only close the help.
    property bool popup_keys: true
    // Draws the list in the visor kit, for a popup showing its visor view.
    property bool visor: false
    readonly property var visor_view: visor_loader.item
    // The visor's left tick meter while help is up, null when the whole list shows.
    readonly property var visor_meter: root.visor_view ? root.visor_view.meter : null
    signal back()
    signal close_requested()

    readonly property var own_entries: KeyHints.parse(root.text).filter(g => !(g.key === "[ ]" && g.desc === "tabs") && !(/^1-\d$/.test(g.key) && g.desc === "select") && !(g.key === "q" && g.desc === "close"))
    readonly property var own_keys: root.own_entries.reduce((keys, g) => keys.concat(g.key.split("/")), [])
    readonly property var general_entries: {
        if (root.general !== null) return root.general;
        if (!root.popup_keys) return [{ key: "?", desc: "close help" }].filter(g => root.own_keys.indexOf(g.key) < 0);
        const e = [];
        if (root.tab_count > 0) {
            e.push({ key: "[ ]", desc: "tabs" });
            e.push({ key: root.tab_count > 1 ? "1-" + Math.min(9, root.tab_count) : "1", desc: "select" });
        }
        if (root.has_views) e.push({ key: "Tab", desc: "views" });
        if (root.searchable) e.push({ key: "/", desc: "search" }, { key: "n/N", desc: "next/prev match" });
        e.push({ key: "Ctrl+h/l", desc: "prev/next module" });
        e.push({ key: "?", desc: "help" }, { key: "Backspace", desc: Popups.back_name !== "" ? "back to " + Popups.back_name : "back" }, { key: "q/Esc", desc: "close" });
        return e.filter(g => root.own_keys.indexOf(g.key) < 0);
    }

    readonly property int cap_ring: KeyHints.cap_ring_width(root.st)
    readonly property real key_column: {
        if (root.st.controller !== "") return Math.min(list.width * 0.5, Math.max(key_metrics.height + root.cap_ring * 2, measure.implicitWidth));
        const h = key_metrics.height + root.cap_ring * 2;
        let w = 0;
        for (const g of root.own_entries.concat(root.general_entries)) w = Math.max(w, key_metrics.advanceWidth(KeyHints.with_glyphs(g.key)));
        return Math.min(list.width * 0.45, Math.max(h, w + 6 + root.cap_ring * 2));
    }
    // Controller rows share the tallest badge's height so button and key rows keep one pitch.
    readonly property real pad_row_height: {
        let h = 0;
        for (let i = 0; i < measure.children.length; i++) h = Math.max(h, measure.children[i].height || 0);
        return h;
    }
    readonly property real step: desc_metrics.height * 2
    readonly property real max_y: Math.max(0, flick.contentHeight - flick.height)
    // Height the whole key list needs: flick margins plus the frame inset below it.
    readonly property real content_height: root.visor_view ? root.visor_view.content_height : list.implicitHeight + 32
    property double last_g_ms: 0

    function scroll_to(y) {
        flick.contentY = Math.max(0, Math.min(root.max_y, y));
    }

    // One row on, or all the way to an end.
    function scroll_step(dir) {
        if (root.visor_view) root.visor_view.move(dir);
        else root.scroll_to(flick.contentY + dir * root.step);
    }

    function scroll_end(dir) {
        if (root.visor_view) root.visor_view.move(dir * root.visor_view.line_count);
        else root.scroll_to(dir < 0 ? 0 : root.max_y);
    }

    onVisibleChanged: if (visible) {
        flick.contentY = 0;
        if (root.visor_view) root.visor_view.first = 0;
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Question || event.text === "?" || event.key === Qt.Key_Backspace) {
            ThemeAudio.play("cancel");
            root.back();
        } else if (root.general !== null && event.key === Qt.Key_Escape) {
            ThemeAudio.play("cancel");
            root.back();
        } else if (root.general !== null && event.key === Qt.Key_Q) {
            root.close_requested();
        } else if (event.key === Qt.Key_Q || event.key === Qt.Key_Escape) {
            ThemeAudio.play("cancel");
            if (root.popup_keys) Popups.close();
            else root.back();
        } else if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
            root.scroll_step(1);
        } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
            root.scroll_step(-1);
        } else if (event.key === Qt.Key_G && (event.modifiers & Qt.ShiftModifier)) {
            root.scroll_end(1);
        } else if (event.key === Qt.Key_G) {
            const now_ms = Date.now();
            if (now_ms - root.last_g_ms < 500) {
                root.last_g_ms = 0;
                root.scroll_end(-1);
            } else {
                root.last_g_ms = now_ms;
            }
        }
        event.accepted = true;
    }

    FontMetrics {
        id: key_metrics
        font.family: KeyHints.cap_font_family(root.st)
        font.pixelSize: KeyHints.cap_font_px(root.st)
        font.bold: root.st.mono_font === root.st.font_family
    }

    FontMetrics {
        id: desc_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-3)
    }

    // Keeps clicks, hover and wheel off the hidden content underneath.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    // Sizes the key column from the badges as drawn, controller buttons included.
    Column {
        id: measure
        opacity: 0
        enabled: false

        Repeater {
            model: root.st.controller !== "" ? root.own_entries.concat(root.general_entries) : []

            KeyBadge {
                required property var modelData
                with_key: true
                key: KeyHints.with_glyphs(modelData.key)
            }
        }
    }

    Component {
        id: help_row_component

        Item {
            id: help_row
            required property var modelData
            width: list.width
            height: Math.max(root.pad_row_height, badge_clip.height, desc_text.implicitHeight)

            Item {
                id: badge_clip
                y: Math.max(0, (Math.max(desc_metrics.height, root.pad_row_height) - height) / 2)
                width: root.key_column
                height: badge.height
                clip: badge.width > width

                KeyBadge {
                    id: badge
                    with_key: true
                    key: KeyHints.with_glyphs(help_row.modelData.key)
                }
            }

            Text {
                id: desc_text
                x: root.key_column + 8
                y: Math.max(0, (root.pad_row_height - desc_metrics.height) / 2)
                width: Math.max(0, help_row.width - x)
                text: help_row.modelData.desc
                wrapMode: Text.Wrap
                color: root.st.text_fg
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-3)
                font.capitalization: root.st.label_caps ? Font.AllUppercase : Font.MixedCase
                font.letterSpacing: root.st.label_spacing
            }
        }
    }

    Flickable {
        id: flick
        visible: !root.visor
        anchors.fill: parent
        anchors.margins: 12
        clip: true
        contentWidth: width
        contentHeight: list.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: list
            width: flick.width - 6
            spacing: 5

            Repeater {
                model: root.own_entries
                delegate: help_row_component
            }

            Item {
                visible: root.own_entries.length > 0
                width: list.width
                height: 4
            }

            MenuSection {
                label: "General"
            }

            Repeater {
                model: root.general_entries
                delegate: help_row_component
            }
        }
    }

    Rectangle {
        visible: !root.visor && flick.contentHeight > flick.height
        x: flick.x + flick.width - width
        y: flick.y + flick.visibleArea.yPosition * flick.height
        width: 2
        height: flick.visibleArea.heightRatio * flick.height
        color: root.st.text_muted
    }

    Loader {
        id: visor_loader
        anchors.fill: parent
        active: root.visor
        sourceComponent: Metroid.VisorKeyHelp {
            own_entries: root.own_entries
            general_entries: root.general_entries
            onBack: root.back()
            onClose_requested: Popups.close()
        }
    }
}
