pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property string popup_layout: ""
    readonly property string console_views: ""
    property string confirm_layout: ""
    readonly property var pal: ({ ok: "green", error: "red" })
    readonly property color selection_bg: "blue"
    readonly property color selection_border: "white"
    readonly property color text_fg: "white"
    readonly property color text_strong: "white"
    readonly property string font_family: "Sans"
    readonly property string title_font_family: "Sans"
    readonly property int font_size: 14

    function for_item(item) {
        return root;
    }
    function fs(k) {
        return 14 + k;
    }
}
