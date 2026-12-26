.pragma library

// Cursor math for a strip of `count` styles.

// The style one step from `index` by key "h" or "l": `index` itself at the last one, and -1 where h steps left off the
// first, which leaves the strip.
function step(index, key, count) {
    if (count <= 0) return index;
    if (key === "h") return index <= 0 ? -1 : index - 1;
    if (key === "l") return Math.min(count - 1, index + 1);
    return index;
}

// `by` styles along (negative back), as far as the strip goes.
function page(index, by, count) {
    if (count <= 0) return index;
    return Math.max(0, Math.min(count - 1, index + by));
}

// The cells in half of a strip `width` wide, never under one.
function half_page_cells(width, cell_width) {
    return Math.max(1, Math.floor(width / cell_width / 2));
}
