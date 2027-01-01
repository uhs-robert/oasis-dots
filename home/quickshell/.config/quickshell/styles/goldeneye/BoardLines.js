.pragma library

// A status board's table top to bottom: { head: true, state } above each run of one state, then
// { head: false, state, index } for each item in it, `index` being its place in `items`.
function lines(items, state_of) {
    const out = [];
    let last = "";
    items.forEach((item, i) => {
        const state = state_of(item);
        if (state !== last) out.push({ head: true, state: state });
        out.push({ head: false, state: state, index: i });
        last = state;
    });
    return out;
}
