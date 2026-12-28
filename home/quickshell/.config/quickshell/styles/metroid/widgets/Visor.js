.pragma library

// The numbers and colours the Metroid dials widgets share. Sizes are px at the default 16 px text: geometry is
// multiplied by unit(), so it only grows, and text by text_px(), which follows the text size both ways.

function unit(font_size) {
    return Math.max(1, font_size / 16);
}

function text_px(n, font_size) {
    return Math.max(1, Math.round(n * font_size / 16));
}

// Colour roles over a style palette (Style.pal). `on` fills what is on.
function colors(pal) {
    const over = (base, top, a) => Qt.tint(base, Qt.alpha(top, a));
    const crust = pal.bg_crust;
    return {
        ink: crust,
        text: pal.fg,
        mid: pal.primary_light,
        soft: over(pal.primary, pal.primary_light, 0.33),
        hair: over(crust, pal.primary, 0.55),
        unlit: over(pal.visual_bg, pal.primary, 0.15),
        on: over(crust, pal.primary_strong, 0.55),
        red: pal.label,
        red_soft: pal.accent
    };
}
