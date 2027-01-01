.pragma library

// The arithmetic of a workspace switch, as pure functions so tests can drive it. A position is an index into the listed
// workspaces, fractional while a switch is on its way.

function clamp(value, low, high) {
    return Math.max(low, Math.min(high, value));
}

function mix(a, b, ratio) {
    return a + (b - a) * ratio;
}

function ease(t) {
    return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
}

function position(state) {
    return state.to < 0 ? -1 : mix(state.from, state.to, ease(state.t));
}

// How much of the marker is on entry `index`: 1 on it, 0 a whole entry away.
function near(pos, index) {
    return pos < 0 ? 0 : Math.max(0, 1 - Math.abs(pos - index));
}

// A per-entry value read at a fractional position.
function at(values, pos) {
    if (values.length === 0) return 0;
    const p = clamp(pos, 0, values.length - 1);
    const low = Math.floor(p);
    return mix(values[low], values[Math.min(values.length - 1, low + 1)], p - low);
}

// The switch after the listed keys or the marked entry changed. `state` is { from, to, key, t }; `marked` is "" when no
// entry says it is shown, which Hyprland reports in passing. `shift` is how far the list moved the old target, for a
// look that keeps positions of its own, and `restart` asks for a new run from `from`. A change of the list alone never
// starts one.
function retarget(state, keys, marked, live) {
    const key = marked !== "" ? marked : state.key;
    const to = keys.indexOf(key);
    if (to < 0) return { from: -1, to: -1, key: "", t: 1, shift: 0, restart: false };
    const known = state.to >= 0;
    const old_at = keys.indexOf(state.key);
    const shift = known && old_at >= 0 ? old_at - state.to : 0;
    if (!known || !live) return { from: to, to: to, key: key, t: 1, shift: shift, restart: false };
    if (key !== state.key) {
        // An empty workspace is destroyed on leaving it: the marker then starts between its two old neighbours.
        const start = old_at >= 0 ? position(state) + shift : state.to - 0.5;
        return { from: clamp(start, 0, keys.length - 1), to: to, key: key, t: 0, shift: shift, restart: true };
    }
    if (state.t >= 1) return { from: to, to: to, key: key, t: 1, shift: shift, restart: false };
    return { from: clamp(state.from + shift, 0, keys.length - 1), to: to, key: key, t: state.t, shift: shift, restart: false };
}

// The length of a run of `count` icons at rest, capped with a "+N" mark of `more` px, and with every icon shown.
function run_lengths(count, size, gap, cap, more) {
    const shown = Math.min(count, cap);
    return {
        capped: shown === 0 ? 0 : shown * (size + gap) - gap + (count > cap ? gap + more : 0),
        full: count === 0 ? 0 : count * (size + gap) - gap
    };
}
