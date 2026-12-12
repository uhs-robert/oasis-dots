.pragma library

// The sums behind Reticle's Bluetooth card slots: a slot's state label, its battery blocks and the order the slots
// are read in. Pure, so the node test can run it.

const battery_block_count = 10;

// Whole lit blocks of the ten for a 0 to 1 charge; no reading lights none.
function battery_blocks(battery, available) {
    if (!available) return 0;
    const b = Math.max(0, Math.min(1, Number(battery) || 0));
    return Math.round(b * battery_block_count);
}

// `d` is {paired, connected, link} with link "connecting", "disconnecting" or "" from the device state; `pair` is
// the pair phase ("pairing", "connecting", "failed") when this device is the one being paired, else "".
function slot_label(d, pair) {
    if (pair === "pairing") return "PAIRING";
    if (pair === "connecting") return "CONNECTING";
    if (pair === "failed") return "FAILED";
    if (d.link === "connecting") return "CONNECTING";
    if (d.link === "disconnecting") return "DISCONNECTING";
    if (d.connected) return "CONNECTED";
    return d.paired ? "PAIRED" : "NEARBY";
}

// The text a dashed empty slot reads.
function empty_text(scanning) {
    return scanning ? "Scanning..." : "Press s to scan";
}

// The cells of the paired grid, then of the nearby grid, in reading order (left to right, row by row). Each cell
// is {kind: "device", row} where row indexes the popup's devices-then-nearby list, or {kind: "empty", text}. The
// paired grid ends in an empty slot when its last row is short (a count that does not fill `columns`), or when
// nothing is nearby; the nearby grid is the nearby devices alone.
function slot_cells(paired_count, nearby_count, scanning, columns = 2) {
    const paired = [];
    for (let i = 0; i < paired_count; i++) paired.push({ kind: "device", row: i });
    if (paired_count % columns !== 0 || nearby_count === 0) paired.push({ kind: "empty", text: empty_text(scanning) });
    const nearby = [];
    for (let i = 0; i < nearby_count; i++) nearby.push({ kind: "device", row: paired_count + i });
    return { paired: paired, nearby: nearby };
}
