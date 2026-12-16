import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.ui.menu

// The ruled section label ("ACTIONS" and a thin solid line) that splits a Reticle system popup's column. In the grid
// popups (`in_grid`), a style whose caps reach every grid text (grid_caps_scope "all") puts it in caps whatever its
// section labels do elsewhere.
MenuSection {
    property bool in_grid: false

    Layout.fillWidth: true
    Layout.topMargin: Math.round(Style.px(4))
    font.capitalization: (in_grid && Style.grid_all_upper) || st.label_caps || st.caps_tracking > 0 ? Font.AllUppercase : Font.MixedCase
}
