.pragma library
.import "gameboy/icons.js" as Gameboy
.import "nes/icons.js" as Nes
.import "snes/icons.js" as Snes
.import "ps1/icons.js" as Ps1
.import "oasis/icons.js" as Oasis
.import "goldeneye/icons.js" as Goldeneye
.import "metroid/icons.js" as Metroid
.import "ff7/icons.js" as Ff7
.import "crt/icons.js" as Crt
.import "ps2/icons.js" as Ps2
.import "halflife/icons.js" as Halflife
.import "tie/icons.js" as Tie
.import "reticle/icons.js" as Reticle
.import "peak/icons.js" as Peak
.import "modern/icons.js" as Modern
.import "terminal/icons.js" as Terminal

// Icon sets a bar style can draw in place of the Nerd Font glyphs: set name -> icon name -> variant -> sprite rows or vector.
var sets = {
    "gameboy": Gameboy.sprites,
    "nes": Nes.sprites,
    "snes": Snes.sprites,
    "ps1": Ps1.vectors,
    "oasis": Oasis.vectors,
    "goldeneye": Goldeneye.vectors,
    "metroid": Metroid.vectors,
    "ff7": Ff7.vectors,
    "crt": Crt.vectors,
    "ps2": Ps2.vectors,
    "halflife": Halflife.vectors,
    "tie": Tie.vectors,
    "reticle": Reticle.vectors,
    "peak": Peak.vectors,
    "modern": Modern.vectors,
    "terminal": Terminal.icons
};

var names = Object.keys(sets);

// An entry is sprite rows (an array of strings), a vector { w, h, body, accent?, dim?, alert?, fill_rule? } (dim and alert are drawn by the Peak set only) drawn on a viewBox w wide and h (24) tall, or text { text, font? } such as an emoji.
function entry(set, name, variant, fallback) {
    const table = sets[set];
    const icon = table ? table[name] : undefined;
    if (!icon) return undefined;
    const drawn = icon[variant];
    const has_drawn = drawn && !(Array.isArray(drawn) && drawn.length === 0);
    // A set that never drew `variant` shows its `fallback` variant instead of dropping to the Nerd Font glyph, so a state the other sets tell apart need not exist in every set.
    return has_drawn || !fallback ? drawn : icon[fallback];
}

// The sprite rows, or null when the module should draw its glyph: no set, an icon or variant the set lacks, one not drawn yet (an empty array), a vector or text.
function sprite(set, name, variant, fallback) {
    const rows = entry(set, name, variant, fallback);
    return Array.isArray(rows) && rows.length > 0 ? rows : null;
}

// The vector entry, or null when the set has no vector for this icon and variant. An entry may be all accent (every segment lit), with an empty body.
function vector(set, name, variant, fallback) {
    const drawn = entry(set, name, variant, fallback);
    return drawn && !Array.isArray(drawn) && (drawn.body || drawn.accent || drawn.dim || drawn.alert) ? drawn : null;
}

// The text entry { text, font? }, or null when the set has no text for this icon and variant.
function text(set, name, variant, fallback) {
    const drawn = entry(set, name, variant, fallback);
    return drawn && !Array.isArray(drawn) && drawn.text ? drawn : null;
}

// The longest text among all of an icon's variants, which a fixed slot measures to stay as wide as its widest variant, or "" when the set draws no text for it.
function widest_text(set, name) {
    const table = sets[set];
    const icon = table ? table[name] : undefined;
    let widest = "";
    for (const variant in icon) {
        const drawn = icon[variant];
        if (drawn && drawn.text && drawn.text.length > widest.length) widest = drawn.text;
    }
    return widest;
}

// The widest and tallest sprite among all of an icon's variants, in sprite pixels, or null when the set does not draw it.
function extent(set, name) {
    const table = sets[set];
    const icon = table ? table[name] : undefined;
    if (!icon) return null;
    let columns = 0;
    let height = 0;
    for (const variant in icon) {
        const rows = icon[variant];
        if (!Array.isArray(rows) || rows.length === 0) continue;
        columns = Math.max(columns, rows[0].length);
        height = Math.max(height, rows.length);
    }
    return columns > 0 ? { columns: columns, rows: height } : null;
}

// The widest and tallest vector among all of an icon's variants, in viewBox units, or null when the set draws no vector for it.
function vector_extent(set, name) {
    const table = sets[set];
    const icon = table ? table[name] : undefined;
    if (!icon) return null;
    let width = 0;
    let height = 0;
    for (const variant in icon) {
        const drawn = icon[variant];
        if (!drawn || Array.isArray(drawn) || !(drawn.body || drawn.accent || drawn.dim || drawn.alert)) continue;
        width = Math.max(width, drawn.w);
        height = Math.max(height, drawn.h);
    }
    return width > 0 ? { w: width, h: height } : null;
}
