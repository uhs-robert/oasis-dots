.pragma library

// The sums behind Reticle's network popup: the stair steps a strength lights, the header's text lines and the split of
// the detail rows into two columns. Pure, so the node test can run it.

const stair_levels = 5;

// Strength 0 to 1 as 0 to 5 lit steps, the same five bands as Network.js signal_glyph: 0.2 is one step, 1 is five.
function stair_steps(strength) {
    const s = Math.max(0, Math.min(1, Number(strength) || 0));
    return Math.min(stair_levels, Math.ceil(Math.round(s * stair_levels * 1e6) / 1e6));
}

function percent_text(strength) {
    return Math.round(Math.max(0, Math.min(1, Number(strength) || 0)) * 100) + "%";
}

// The line under the connected name. Speed arrives with the details fetch, so the IP shows alone until then.
function address_line(ipv4, speed) {
    if (!ipv4) return "";
    return speed ? ipv4 + " / " + speed : ipv4;
}

// "WPA2 / 2.4 GHz"; the band is missing when the scan row has none.
function security_line(security, band) {
    return [security, band].filter(x => !!x).join(" / ");
}

// Detail rows left to right: the network's own facts on the left, its address facts on the right.
const right_labels = ["IPv4", "Gateway", "DNS", "IPv6", "MAC", "Speed"];

function split_details(rows) {
    const right = rows.filter(r => right_labels.indexOf(r.label) >= 0);
    return { left: rows.filter(r => right_labels.indexOf(r.label) < 0), right: right };
}
