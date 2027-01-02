import QtQuick
import qs.theme

// A browse card's or list row's body: the provider's component given the item, its query match and whether it is
// selected.
Loader {
    id: root

    property var result: ({ item: {}, positions: [] })
    property bool is_selected: false
    // The GridTile behind a card, whose greys a card that declares `muted_ink` and `dim_ink` takes.
    property var tile: null

    Binding {
        target: root.item
        property: "entry"
        value: root.result.item
        when: root.status === Loader.Ready
    }

    Binding {
        target: root.item
        property: "positions"
        value: root.result.positions
        when: root.status === Loader.Ready
    }

    Binding {
        target: root.item
        property: "selected"
        value: root.is_selected
        when: root.status === Loader.Ready
    }

    Binding {
        target: root.item
        property: "muted_ink"
        value: root.tile ? root.tile.muted_ink : Style.text_muted
        when: root.status === Loader.Ready && !!root.tile && root.item.muted_ink !== undefined
    }

    Binding {
        target: root.item
        property: "dim_ink"
        value: root.tile ? root.tile.dim_ink : Style.text_dim
        when: root.status === Loader.Ready && !!root.tile && root.item.dim_ink !== undefined
    }
}
