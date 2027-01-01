import QtQuick

// Base of a workspace look that draws its own row, or column on a side bar. Everything comes from the Workspaces
// module, so a look is added there with `host:` alone.
Item {
    id: root

    required property Item host

    readonly property var workspaces: root.host.workspace_list
    readonly property bool compact: root.host.compact
    readonly property bool vertical: root.host.vertical
    // On a side bar this is the bar's width.
    readonly property int bar_height: root.host.bar_height
    // What a column may use across a side bar, clear of the island's edges.
    readonly property int column_width: Math.max(20, Math.min(32, root.bar_height - 4))
    readonly property int row_height: Math.min(34, root.bar_height)
    readonly property int default_glyph: root.compact ? 13 : 15
    // The app icons' size and spacing; a look with less room sets a smaller glyph.
    property int glyph: root.default_glyph
    readonly property int icon_gap: 3

    // How far a slot's icons run. Worked out, so a look's sizes are right before a positioner has run.
    function icons_length(count, glyph) {
        return count ? count * glyph + (count - 1) * root.icon_gap : 0;
    }
}
