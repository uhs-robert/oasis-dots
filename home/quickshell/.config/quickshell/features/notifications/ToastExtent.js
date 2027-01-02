.pragma library

// Pure helpers for the toast stack (NotificationToasts.qml), kept here so node can test them: the drawer's single
// animated depth, and who holds a place in a floating stack that moves.

// What a tall card is allowed to measure when the drawer's window is sized; a taller one is clipped, not grown into.
// That is 200 for a plain card plus the 26 a title strip adds (ToastHead.qml).
const TALL_CARD = 226;
const SPACING = 8;
// The toasts' own inset from the drawer body's edges.
const PAD = 8;
const MAX_CARDS = 5;

// The fixed window depth: five tall cards, or what the screen leaves, whichever is less. A fuller stack clips its last
// card instead of dropping the oldest.
function window_depth(available) {
    return Math.max(0, Math.min(MAX_CARDS * TALL_CARD + (MAX_CARDS - 1) * SPACING + PAD * 2, available));
}

// The depth the drawer opens to: the cards' height, capped at `cap`. An empty stack keeps `last`, so the fold has a
// height to shrink from.
function stack_height(content_height, count, last, cap) {
    if (count === 0) return last;
    return Math.max(0, Math.min(content_height, cap));
}

// A growing drawer eases out, a shrinking one in and faster.
function opening(target, extent) {
    return target > extent;
}

// How long the drawer takes to move: opening is slower than folding.
function duration(target, extent) {
    return opening(target, extent) ? 190 : 120;
}

// Whether a card's hover changes its timer. Cards slide under a still cursor while the drawer moves, so hover is
// ignored then and settled once: pause a hovered card not yet held, resume a held one the cursor has left.
function hover_action(moving, hovered, held) {
    if (moving || hovered === held) return "none";
    return hovered ? "pause" : "resume";
}

// The toast_enter values that also set how a floating card leaves and moves over. `push` is how long the cards under a
// new or a gone one take to move, `wait` how long a new one holds back while they clear its place.
const MOTIONS = {
    window: { push: 110, ease: "Linear", wait: 100 },
    hud: { push: 140, ease: "OutQuad", wait: 120 },
    drift: { push: 260, ease: "OutCubic", wait: 160 },
    cells: { push: 130, ease: "Linear", wait: 120 }
};

// The places of the stack, newest first, after it changed to `entries`. Each is { key, entry, leaving }: the key is the
// card's identity, so a notification that replaces another under the same id gets a card of its own. With
// `keeps_leaving` an entry that is gone keeps its place, marked leaving, until its card has played its way out.
function next_places(places, entries, keeps_leaving, new_key) {
    const next = entries.map(entry => {
        const held = places.find(place => !place.leaving && place.entry.id === entry.id);
        return { key: held ? held.key : new_key(), entry: entry, leaving: false };
    });
    if (!keeps_leaving) return next;
    // From the last up, so the place under each leaving one is already in the list.
    for (let i = places.length - 1; i >= 0; i--) {
        const place = places[i];
        if (next.some(other => other.entry.id === place.entry.id)) continue;
        const under = i + 1 < places.length ? next.findIndex(other => other.key === places[i + 1].key) : -1;
        next.splice(under < 0 ? next.length : under, 0, { key: place.key, entry: place.entry, leaving: true });
    }
    return next;
}

// `distance` still to go, in equal steps of about `step`, `total` being the whole way.
function stepped(distance, total, step) {
    const even_step = Math.abs(total) / Math.max(1, Math.round(Math.abs(total) / step));
    return even_step > 0 ? Math.round(Math.round(distance / even_step) * even_step) : 0;
}
