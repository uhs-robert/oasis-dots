.pragma library

// The sums behind Peak's pollutant cards, alert time bars and sun and moon timeline. Pure, so the node test can run
// it. Times of day are minutes from the location's midnight (0 to 1440).

const day_minutes = 1440;

// WHO 24-hour guideline values in ug/m3. Ozone's 100 is an 8-hour figure; the owner chose it for every reading.
const who = { pm25: 15, pm10: 45, ozone: 100 };

const pollutant_blocks = 10;

// Reading as a share of its guideline; null when the feed has no reading.
function share_of(reading, guideline) {
    if (reading === null || reading === undefined || isNaN(reading)) return null;
    return reading / guideline;
}

// Below half the guideline is good, up to the guideline is moderate, above it is high.
function band_of(share) {
    if (share === null) return "none";
    if (share < 0.5) return "good";
    if (share <= 1) return "moderate";
    return "high";
}

const band_labels = { good: "GOOD", moderate: "MODERATE", high: "HIGH", none: "NO DATA" };

// Lit blocks of the 10-block pollutant bar.
function pollutant_lit(share) {
    if (share === null) return 0;
    return Math.min(pollutant_blocks, Math.round(share * pollutant_blocks));
}

// How far through its window an alert is, 0 to 1. An alert that has not started, or has no end, is 0.
function elapsed_share(onset_ms, ends_ms, now_ms) {
    if (!(ends_ms > onset_ms) || !(now_ms > onset_ms)) return 0;
    return Math.min(1, (now_ms - onset_ms) / (ends_ms - onset_ms));
}

// "HH:MM" to minutes, or null.
function hm_minutes(hm) {
    if (!hm) return null;
    const parts = hm.split(":");
    if (parts.length !== 2) return null;
    return parseInt(parts[0], 10) * 60 + parseInt(parts[1], 10);
}

// "9h 20m" between sunrise and sunset, or a dash when either is missing or the sun never rises.
function day_length(sunrise, sunset) {
    const rise = hm_minutes(sunrise);
    const set = hm_minutes(sunset);
    if (rise === null || set === null || set <= rise) return "—";
    const mins = set - rise;
    return Math.floor(mins / 60) + "h " + (mins % 60) + "m";
}

// An instant as minutes after the location's midnight, or null for no instant.
function minutes_since(instant_ms, midnight_ms) {
    if (instant_ms === null || instant_ms === undefined) return null;
    return (instant_ms - midnight_ms) / 60000;
}

// The stretches of the day a body is up, as [from, to] pairs. The moon search covers 24 hours from midnight, so a
// day can hold only a rise (up to the day's end), only a set (up from its start), or a set before a rise (two stretches).
function up_segments(rise, set, always_up, always_down) {
    if (always_up) return [[0, day_minutes]];
    if (always_down) return [];
    if (rise === null && set === null) return [];
    if (rise === null) return [[0, set]];
    if (set === null) return [[rise, day_minutes]];
    if (rise <= set) return [[rise, set]];
    return [[0, set], [rise, day_minutes]];
}

// Which of `count` equal cells the segments light: a cell is lit when its midpoint falls inside a segment.
function lit_cells(segments, count) {
    const cell = day_minutes / count;
    const lit = [];
    for (let i = 0; i < count; i++) {
        const mid = (i + 0.5) * cell;
        lit.push(segments.some(s => mid >= s[0] && mid <= s[1]));
    }
    return lit;
}

// The cell the now marker sits in, or -1 when there is no marker.
function marker_cell(now_minutes, count) {
    if (now_minutes === null || now_minutes < 0 || now_minutes >= day_minutes) return -1;
    return Math.floor(now_minutes / (day_minutes / count));
}

// Eight axis labels at three-hour steps: "12A", "3A" ... or "00", "03" ...
function axis_labels(h24) {
    const labels = [];
    for (let h = 0; h < 24; h += 3) {
        labels.push(h24 ? (h < 10 ? "0" : "") + h : (h % 12 || 12) + (h < 12 ? "A" : "P"));
    }
    return labels;
}

// Index 0-7 of the eight phases for a phase fraction 0-1 (0 new, 0.5 full); each phase spans an eighth centered on its point.
function phase_index(phase) {
    return Math.floor((((phase + 0.0625) % 1) + 1) % 1 / 0.125);
}

const phase_labels = ["NEW", "WAX C", "1ST Q", "WAX G", "FULL", "WAN G", "LAST Q", "WAN C"];
