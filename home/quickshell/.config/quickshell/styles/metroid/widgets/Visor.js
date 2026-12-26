.pragma library
.import "../../../ui/frames/PanelCuts.js" as Cuts

// The numbers and colours the visor kit shares. Sizes are px at the default 16 px text: geometry is multiplied by
// unit(), so it only grows, and text by text_px(), which follows the text size both ways.

const column = 280;
const width = 352;

function unit(font_size) {
    return Cuts.brow_unit(font_size);
}

function text_px(n, font_size) {
    return Math.max(1, Math.round(n * font_size / 16));
}

// Room above and below the column, in px before unit(): the heading (28) is part of `head`. `variant` is "visor",
// "side" or "drawer"; `flip` is a bottom bar, where the chin and its notch are at the top.
function pads(variant, flip) {
    if (variant === "drawer") return flip ? { head: 36, foot: 8 } : { head: 28, foot: 12 };
    if (variant === "side") return { head: 33, foot: 14 };
    return flip ? { head: 36, foot: 14 } : { head: 34, foot: 14 };
}

// Colour roles over a style palette (Style.pal). `cursor` is for the cursor and nothing else, `on` fills what is on.
function colors(pal) {
    const over = (base, top, a) => Qt.tint(base, Qt.alpha(top, a));
    const crust = pal.bg_crust;
    return {
        ink: crust,
        text: pal.fg,
        text_strong: pal.fg_strong,
        mid: pal.primary_light,
        title: pal.primary,
        soft: over(pal.primary, pal.primary_light, 0.33),
        hair: over(crust, pal.primary, 0.55),
        unlit: over(pal.visual_bg, pal.primary, 0.15),
        rim: pal.primary_strong,
        cursor: pal.secondary,
        cursor_soft: over(pal.secondary, crust, 0.78),
        on: over(crust, pal.primary_strong, 0.55),
        red: pal.label,
        red_soft: pal.accent,
        danger: over(crust, pal.label, 0.17)
    };
}

// Whether tick `i` of `n`, counted from the bottom, falls in the lit run from..to (fractions of the column).
function tick_lit(i, n, from, to) {
    return i / n >= from - 0.001 && (i + 1) / n <= to + 0.03;
}

// The lit run for a list scrolled to row `first` with `shown` of `total` rows visible: the top of the list is at the
// top of the ticks.
function list_window(first, shown, total) {
    if (total <= 0 || shown >= total) return { from: 0, to: 1 };
    const to = 1 - Math.max(0, Math.min(total - shown, first)) / total;
    return { from: to - shown / total, to: to };
}
