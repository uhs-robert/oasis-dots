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

// Where a position in the list `before` is in the list `keys`. A workspace that vanished counts as its surviving
// neighbour on the side of `target` (an index in `keys`), so the marker never lights one the switch does not cross.
function relocate(pos, before, keys, target) {
    const place = index => {
        const here = keys.indexOf(before[index]);
        if (here >= 0) return here;
        let low = 0, high = keys.length - 1;
        for (let i = index - 1; i >= 0; i--) {
            if (keys.indexOf(before[i]) >= 0) { low = keys.indexOf(before[i]); break; }
        }
        for (let i = index + 1; i < before.length; i++) {
            if (keys.indexOf(before[i]) >= 0) { high = keys.indexOf(before[i]); break; }
        }
        return clamp(target, low, high);
    };
    if (before.length === 0) return clamp(pos, 0, keys.length - 1);
    const p = clamp(pos, 0, before.length - 1);
    return mix(place(Math.floor(p)), place(Math.ceil(p)), p - Math.floor(p));
}

// The switch after the listed keys or the marked entry changed. `state` is { from, to, key, keys, t }; `marked` is ""
// when no entry says it is shown, which Hyprland reports in passing. `restart` asks for a new run from `from`, and a
// change of the list alone never starts one. `move` takes a position in the old list to the new one, for a look that
// keeps positions of its own.
function retarget(state, keys, marked, live) {
    const key = marked !== "" ? marked : state.key;
    const to = keys.indexOf(key);
    if (to < 0) return { from: -1, to: -1, key: "", keys: keys, t: 1, restart: false, move: pos => pos };
    const known = state.to >= 0;
    const move = pos => known ? relocate(pos, state.keys, keys, to) : to;
    const next = (from, t, restart) => ({ from: from, to: to, key: key, keys: keys, t: t, restart: restart, move: move });
    if (!known || !live) return next(to, 1, false);
    if (key !== state.key) return next(move(position(state)), 0, true);
    if (state.t >= 1) return next(to, 1, false);
    return next(move(state.from), state.t, false);
}

// The length of a run of `count` icons at rest, capped with a "+N" mark of `more` px, and with every icon shown.
function run_lengths(count, size, gap, cap, more) {
    const shown = Math.min(count, cap);
    return {
        capped: shown === 0 ? 0 : shown * (size + gap) - gap + (count > cap ? gap + more : 0),
        full: count === 0 ? 0 : count * (size + gap) - gap
    };
}
