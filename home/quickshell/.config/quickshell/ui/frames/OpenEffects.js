.pragma library

// The open effects a style names with its open_effect token, one row per kind: file is the effect item under open/
// (empty when the kind is drawn elsewhere), ms its own length, drawer whether it plays inside a frame drawer, at_open
// whether it starts with the opening itself instead of after the popup's accent line.
// "lockon" is drawn by FrameTicks and the content fade, and keeps its timing in the style's lockon_ms.
var rows = {
    lockon: { file: "", ms: 0, drawer: false, at_open: false },
    static: { file: "StaticFx.qml", ms: 150, drawer: true, at_open: true },
    dither: { file: "DitherFx.qml", ms: 340, drawer: true, at_open: false },
    sweep: { file: "SweepFx.qml", ms: 280, drawer: true, at_open: false }
};

function row_of(kind, registry) {
    const table = registry || rows;
    return Object.prototype.hasOwnProperty.call(table, kind) ? table[kind] : null;
}

function known(kind, registry) {
    return row_of(kind, registry) !== null;
}

function drawer_ok(kind, registry) {
    const row = row_of(kind, registry);
    return row !== null && row.drawer === true;
}

function at_open(kind, registry) {
    const row = row_of(kind, registry);
    return row !== null && row.at_open === true;
}

function file_of(kind, registry) {
    const row = row_of(kind, registry);
    return row === null ? "" : row.file;
}

// Milliseconds before the surface's animation scale; the lockon kind reads the style's own.
function ms_of(kind, st, registry) {
    const row = row_of(kind, registry);
    if (row === null) return 0;
    return kind === "lockon" ? st.lockon_ms : row.ms;
}
