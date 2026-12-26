.pragma library

// Cursor math for a grid of `count` cards in `columns`, the last row possibly short.

// The card one step from `index` by key `key` ("h", "j", "k" or "l"): `index` itself at an edge, and -1 where h
// steps left out of the first column, which leaves the grid.
function step(index, key, columns, count) {
    if (count <= 0 || columns <= 0) return index;
    const column = index % columns;
    switch (key) {
    case "h":
        return column === 0 ? -1 : index - 1;
    case "l":
        return column === columns - 1 || index + 1 >= count ? index : index + 1;
    case "k":
        return index < columns ? index : index - columns;
    case "j": {
        if (index + columns < count) return index + columns;
        // Down into a short last row lands on its last card.
        const on_last_row = Math.floor(index / columns) === Math.floor((count - 1) / columns);
        return on_last_row ? index : count - 1;
    }
    }
    return index;
}

// `rows` rows down (negative up) in the same column, as far as the grid goes.
function page(index, rows, columns, count) {
    let at = index;
    const key = rows > 0 ? "j" : "k";
    for (let n = Math.abs(rows); n > 0; n--) at = step(at, key, columns, count);
    return at;
}

// The rows in half of a view `height` tall, never under one. Cards sit `gap` apart, with none after the last.
function half_page_rows(height, card_height, gap) {
    return Math.max(1, Math.floor((height + gap) / (card_height + gap) / 2));
}

// The most columns up to `wanted` whose cards are at least `min_card` wide in `width`, never under one.
function columns_for(width, min_card, gap, wanted) {
    return Math.max(1, Math.min(wanted, Math.floor((width + gap) / (min_card + gap))));
}
