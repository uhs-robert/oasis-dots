pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var pal: ({ bg_shadow: "black" })
    readonly property bool chip_tabs: false
    readonly property bool chip_brackets: false
    readonly property color tab_well: "transparent"
    readonly property color tab_brackets: "transparent"
    readonly property color pixel_border: "transparent"
    readonly property bool tab_caps: false
    readonly property bool tab_keys: false
    readonly property bool hand_cursor: false
    readonly property real caps_tracking: 0
    readonly property real label_spacing: 0
    readonly property string font_family: "Sans"
    readonly property string mono_font: "Monospace"
    readonly property string label_font_family: "Sans"
    readonly property string key_cap: ""
    readonly property int key_size: 0

    function for_item(item) {
        return root;
    }
    function fs(k) {
        return 14 + k;
    }
    function px(n) {
        return n;
    }
    function radius(r) {
        return r;
    }
}
