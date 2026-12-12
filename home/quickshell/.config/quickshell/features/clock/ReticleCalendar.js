.pragma library

// The sum behind Reticle's calendar agenda. Pure, so the node test can run it.

// First visible index of a list that shows `rows` of `total` and keeps `index` in view.
function window_start(index, total, rows) {
    return Math.max(0, Math.min(index - rows + 1, total - rows));
}
