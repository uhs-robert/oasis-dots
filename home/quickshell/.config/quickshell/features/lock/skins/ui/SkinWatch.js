.pragma library

// What counts as a lock skin's runtime failure in the host's own log, and which keys a skin may see. Pure, so node tests it.

// The file log gives each record's first line a timestamp and no colour; a continuation line of a multi-line message has
// none, so text quoted in a message cannot pass for an error.
// Only these classes count: they are script errors. "Unable to assign [undefined]" and component-load warnings are left out,
// because Goldeneye loads optional parts on purpose and a plain missing ctx field costs one label, not the screen.
const error_line = /^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3}\s+WARN\s+scene:\s+@features\/lock\/skins\/(\S+?)\[\d+:-?\d+\]:\s+(TypeError|ReferenceError|RangeError):/;
const shared_folders = ["ui/", "sound/", "screensavers/"];

const timestamp = /^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3}\s+/;

function strip_ansi(line) {
    return String(line).replace(/\x1b\[[0-9;]*[A-Za-z]/g, "");
}

function new_state(marker) {
    return { marker: marker, armed: false, hit: false };
}

// True when `path` (relative to skins/) is the active skin's file, its own folder or a folder every skin shares.
// A line cannot say which instance threw, so a shared-folder error counts for whichever watcher sees it.
function owns_path(path, skin_file) {
    if (shared_folders.some(folder => path.indexOf(folder) === 0)) return true;
    if (!skin_file) return false;
    if (path === skin_file) return true;
    const folder = skin_file.replace(/\.qml$/, "").toLowerCase() + "/";
    return path.indexOf(folder) === 0;
}

// Feeds one log line. Lines before the watcher's own start marker never count, so the tail the follower prints is harmless.
// Returns the next state, whether this line is the first failure, and that line.
function scan(state, line, opts) {
    const text = strip_ansi(line);
    if (!state.armed) {
        const armed = state.marker !== "" && text.indexOf(state.marker) >= 0;
        return { state: { marker: state.marker, armed: armed, hit: false }, hit: false, first_line: "" };
    }
    if (state.hit) return { state: state, hit: false, first_line: "" };
    const found = text.match(error_line);
    if (!found || !owns_path(found[1], (opts || {}).skin_file || "")) return { state: state, hit: false, first_line: "" };
    return { state: { marker: state.marker, armed: true, hit: true }, hit: true, first_line: text.replace(timestamp, "").trim() };
}

const qt_key_backspace = 0x01000003;

// Where a NORMAL-mode key goes: "skin" (offered; the skin's true consumes it), "both" (offered, then the host acts on it
// whatever the skin answers) or "host" (never offered). The host owns the keys that start or edit the password, so a skin
// cannot swallow them: `i` always enters INSERT, Backspace never reaches a skin. Enter stays with skins, which use it in
// their menus; a swallowed Enter cannot block typing, since `i` and every printable key still start the password.
function offer_key(key, text, ctrl) {
    if (key === qt_key_backspace) return "host";
    if (!ctrl && text === "i") return "both";
    return "skin";
}
