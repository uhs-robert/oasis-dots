import QtQuick
import qs.theme
import qs.ui.gauges

// The linear gauge of a grid popup's tile, `value` (0-1) of the way along. A style names its own in meter_art under
// "grid_gauge" ("<style>/<File>.qml", a widget that takes this item as `gauge` and draws from its properties), or one
// for a single `kind` of gauge under "grid_gauge_<kind>" (grid_gauge_countdown);
// without one the segments are ui/gauges/Meter, so the meter_* tokens skin it. `blocks` is the segment count in blocks mode
// and `ticks` the division count in ticks mode; `hot` and `on_selection` reach Meter, `accent` and `ink` only the style's art.
Item {
    id: root

    property real value: 0
    property string mode: "blocks"
    property int blocks: 10
    property int ticks: 10
    property bool mark_last: false
    property bool hot: false
    // Lit segments stay visible on an inverse-selected tile.
    property bool on_selection: false
    property color accent: Theme.theme_primary_light
    property color ink: Theme.fg_strong
    // What the gauge reads (charge, output, bt_battery...), for a style's art for that kind alone.
    property string kind: ""

    readonly property string art: (root.kind !== "" ? Style.meter_art["grid_gauge_" + root.kind] : "") || Style.meter_art.grid_gauge || ""

    implicitHeight: root.art !== "" ? Math.round(Style.px(root.mode === "blocks" ? 11 : 12)) : Style.meter_height > 0 ? Style.meter_height : Style.px(10)
    implicitWidth: Math.round(Style.px(120))

    Loader {
        anchors.fill: parent
        active: root.art !== ""
        source: StyleArt.widget_url(root.art)
        onLoaded: item.gauge = root
    }

    Meter {
        visible: root.art === ""
        width: root.width
        implicitHeight: root.implicitHeight
        value: root.value
        hot: root.hot
        on_selection: root.on_selection
        segment_count: root.mode === "blocks" ? root.blocks : root.ticks
        // The grid is the popup's own name here, so no meter_art key for the popup (volume, battery) replaces it.
        art_key: "grid_gauge_default"
    }
}
