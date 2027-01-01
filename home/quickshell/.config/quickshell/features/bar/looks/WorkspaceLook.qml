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
    property int glyph: root.compact ? 13 : 15
    property int icon_gap: 3
    // The bar_workspace_* and pill tokens of the style whose set is picked, for a look drawn from them: another style
    // may have borrowed it.
    readonly property var pill_tokens: root.host.pill_tokens
    // Set by a look that draws the lualine fills behind itself.
    property bool lualine_fill: false
}
