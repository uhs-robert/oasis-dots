import QtQuick
import Quickshell
import Quickshell.Io
import qs.features.popups
import qs.theme
import "ClipboardFilter.js" as ClipboardFilter

// cliphist history, newest first: Enter copies an entry back, `x` deletes it in place, `C` clears the lot after a yes/no,
// `f` narrows it to text or images.
PickerProvider {
    id: root

    name: "clipboard"
    start_group: "browse"
    layout: "browse"
    default_preview_size: "m"
    title: "Clipboard"
    placeholder: "Search clipboard"
    verb: "copy"
    rank_by_usage: false
    keep_order: true
    actions: [{ key: "x", desc: "delete" }, { key: "C", desc: "clear all", needs_item: false }, { key: "f", desc: "filter", needs_item: false }]
    // Every listed entry; `items` is the ones the type filter keeps.
    property var entries: []
    // "all", "text" or "image" (ClipboardFilter.filters); every open starts at "all".
    property string filter: "all"
    items: root.entries.filter(e => ClipboardFilter.kept_by_filter(e.kind, root.filter))
    status_text: ClipboardFilter.filter_labels[root.filter]
    status_active: root.filter !== "all"

    readonly property string cache_dir: (Quickshell.env("XDG_RUNTIME_DIR") || Quickshell.cacheDir) + "/quickshell-cliphist"
    readonly property string text_icon: Quickshell.iconPath("text-x-generic", "edit-paste")
    readonly property string image_icon: Quickshell.iconPath("image-x-generic", "edit-paste")
    readonly property var image_exts: ["png", "jpeg", "jpg", "gif", "bmp", "webp"]

    // id -> decoded text / image file url, filled lazily for the preview and the cards on screen.
    property var texts: ({})
    property var images: ({})
    // Entries waiting for decode_proc, the preview's first.
    property var pending: []
    // Id of the entry decode_proc is decoding, "" when idle.
    property string decoding_id: ""
    // True from a successful wipe until the thumbnails are deleted; no decode starts meanwhile.
    property bool clearing: false
    // Counts successful wipes, so a decode started before one never lands its result after it.
    property int clear_gen: 0
    // Lists up to this seq started before a wipe ended, so their rows may be cleared ones.
    property int stale_seq: 0
    property var delete_queue: []
    // id -> -1 while its delete runs, then the first list seq that is sure to omit it.
    property var deleting: ({})
    property int list_seq: 0
    property int ready_seq: 0
    property bool relist: false
    property int items_seq: 0
    // Actions wait for a list started after this open, so a fast `x` never hits a stale row.
    readonly property bool ready: root.ready_seq > 0 && root.items_seq >= root.ready_seq

    function parse(text) {
        const out = [];
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab <= 0) continue;
            const id = line.slice(0, tab);
            if (root.deleting[id] !== undefined) continue;
            const shown = line.slice(tab + 1);
            const bin = /^\[\[ binary data (\S+ \S+)(?: (\S+))?(?: (\d+)x(\d+))? \]\]$/.exec(shown);
            const ext = bin && bin[2] ? bin[2].toLowerCase() : "";
            const is_image = !!bin && root.image_exts.indexOf(ext) >= 0;
            out.push({
                id: id,
                line: line,
                kind: is_image ? "image" : bin ? "binary" : "text",
                ext: ext,
                label: is_image ? "Image " + (bin[3] ? bin[3] + "x" + bin[4] : ext) : bin ? "Binary data" : shown,
                // An image's label already carries its size in pixels.
                description: bin ? [ext.toUpperCase(), bin[3] && !is_image ? bin[3] + "x" + bin[4] : "", bin[1]].filter(s => s !== "").join(" · ") : "",
                icon_path: is_image ? root.image_icon : root.text_icon,
                keywords: bin ? ["image", ext] : []
            });
        }
        return out;
    }

    function keep_only(map, ids) {
        const next = {};
        for (const k in map) if (ids[k]) next[k] = map[k];
        return next;
    }

    function listed(text, seq) {
        const d = {};
        for (const id in root.deleting) if (root.deleting[id] < 0 || root.deleting[id] > seq) d[id] = root.deleting[id];
        root.deleting = d;
        const next = root.parse(text);
        const ids = {};
        for (const e of next) ids[e.id] = true;
        root.texts = root.keep_only(root.texts, ids);
        root.images = root.keep_only(root.images, ids);
        root.items_seq = seq;
        root.entries = next;
        // An empty list is never swept: it is what a cliphist that lost its database reads like, and a clear deletes the
        // thumbnails itself.
        if (next.length === 0) return;
        const keep = next.filter(e => e.kind === "image").map(e => e.id);
        Quickshell.execDetached(["sh", "-c", "cd \"$1\" 2>/dev/null || exit 0; shift; keep=\" $* \"; for f in *; do [ -f \"$f\" ] || continue; case \"$keep\" in *\" ${f%%.*} \"*) ;; *) rm -f -- \"$f\" ;; esac; done", "sh", root.cache_dir].concat(keep));
    }

    // A list already running may predate a change, so it runs once more after it lands.
    function start_list() {
        if (list_proc.running) {
            root.relist = true;
            return;
        }
        root.list_seq++;
        list_proc.seq = root.list_seq;
        // A result is paired with the exit code of its own run only.
        list_proc.pending_text = null;
        list_proc.pending_code = null;
        list_proc.running = true;
    }

    // Mode "delete" opens in NORMAL, ready for `x`.
    function refresh(arg) {
        root.starts_insert = arg !== "delete";
        root.filter = "all";
        root.ready_seq = root.list_seq + 1;
        root.start_list();
    }

    function needs_decode(entry) {
        if (!entry || !entry.id || entry.kind === "binary" || entry.id === root.decoding_id) return false;
        return entry.kind === "text" ? root.texts[entry.id] === undefined : root.images[entry.id] === undefined;
    }

    // `first` puts it ahead of the cards' requests: the preview's entry.
    function request(entry, first) {
        if (!root.needs_decode(entry)) return;
        const rest = root.pending.filter(e => e.id !== entry.id);
        root.pending = first ? [entry].concat(rest) : rest.concat([entry]);
        root.decode_next();
    }

    // One decode at a time, skipping queued entries decoded since. Output starts with "<kind> <id>", so a late result
    // can never land on the wrong entry.
    function decode_next() {
        if (root.decoding_id !== "" || root.clearing) return;
        let entry = null;
        while (root.pending.length > 0 && !entry) {
            const next = root.pending[0];
            root.pending = root.pending.slice(1);
            if (root.needs_decode(next)) entry = next;
        }
        if (!entry) return;
        root.decoding_id = entry.id;
        decode_proc.gen = root.clear_gen;
        decode_proc.command = entry.kind === "image"
            ? ["sh", "-c", "f=\"$1/$2.$3\"; mkdir -p \"$1\" && { [ -s \"$f\" ] || { cliphist decode \"$2\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\"; }; } && printf 'image %s\\n%s' \"$2\" \"$f\"", "sh", root.cache_dir, entry.id, entry.ext]
            : ["sh", "-c", "printf 'text %s\\n' \"$1\"; cliphist decode \"$1\" | head -c 6000", "sh", entry.id];
        decode_proc.running = true;
    }

    function decoded(out) {
        const nl = out.indexOf("\n");
        const head = /^(image|text) (\d+)$/.exec(nl > 0 ? out.slice(0, nl) : "");
        if (!head) return;
        const is_image = head[1] === "image";
        const id = head[2];
        const next = Object.assign({}, is_image ? root.images : root.texts);
        next[id] = is_image ? "file://" + out.slice(nl + 1) : out.slice(nl + 1);
        if (is_image) root.images = next; else root.texts = next;
    }

    function activate(item) {
        if (!root.ready) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist decode | wl-copy", "sh", item.line]);
    }

    // The row goes at once; the history is re-read after the last queued delete lands.
    function run_action(key, item) {
        if (key === "f") {
            root.filter = ClipboardFilter.cycled_filter(root.filter);
            return;
        }
        if (key === "C") {
            if (root.ready) Confirm.ask("Clear all clipboard history?", "", root.clear_answered);
            return;
        }
        if (key !== "x" || !root.ready || root.deleting[item.id] !== undefined) return;
        const d = Object.assign({}, root.deleting);
        d[item.id] = -1;
        root.deleting = d;
        root.entries = root.entries.filter(e => e.id !== item.id);
        root.delete_queue = root.delete_queue.concat([item]);
        root.flush_deletes();
    }

    // The confirm card replaced the picker, so either explicit answer brings it back (q or another popup does not); a yes waits for the wipe so it lists empty.
    function reopen() {
        // "delete" opens in NORMAL, so a second `C` is a command, not search text.
        Pickers.open(root.name, null, undefined, undefined, undefined, "delete");
    }

    function clear_answered(yes, explicit) {
        if (!explicit) return;
        if (yes) wipe_proc.running = true;
        else root.reopen();
    }

    function flush_deletes() {
        if (delete_proc.running || root.delete_queue.length === 0) return;
        const batch = root.delete_queue;
        root.delete_queue = [];
        delete_proc.batch = batch.map(e => e.id);
        delete_proc.command = ["sh", "-c", "printf '%s\\n' \"$@\" | cliphist delete", "sh"].concat(batch.map(e => e.line));
        delete_proc.running = true;
    }

    Process {
        id: list_proc
        property int seq: 0
        property var pending_text: null
        property var pending_code: null

        // The collector can finish after the exit signal, so the list counts once both are in. Only a clean exit
        // replaces the rows, and a relist asked for meanwhile starts after either outcome.
        function settle() {
            if (list_proc.pending_code === null) return;
            if (list_proc.pending_text === null && list_proc.pending_code === 0) return;
            const ok = list_proc.pending_code === 0;
            const text = list_proc.pending_text;
            list_proc.pending_text = null;
            list_proc.pending_code = null;
            if (ok && list_proc.seq > root.stale_seq) root.listed(text, list_proc.seq);
            if (root.relist) {
                root.relist = false;
                Qt.callLater(root.start_list);
            }
        }

        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                list_proc.pending_text = text;
                list_proc.settle();
            }
        }
        onExited: code => {
            list_proc.pending_code = code;
            list_proc.settle();
        }
    }

    Process {
        id: decode_proc
        property int gen: 0
        stdout: StdioCollector {
            onStreamFinished: if (decode_proc.gen === root.clear_gen) root.decoded(text)
        }
        onExited: {
            root.decoding_id = "";
            if (root.clearing) root.finish_clear();
            Qt.callLater(root.decode_next);
        }
    }

    // A failed wipe deletes nothing. After a good one the decode still running is waited for (its file lands before it
    // exits), then the cache goes before the picker reopens, so no thumbnail of a later copy can be hit.
    function finish_clear() {
        if (decode_proc.running || clear_cache_proc.running) return;
        clear_cache_proc.running = true;
    }

    Process {
        id: wipe_proc
        command: ["cliphist", "wipe"]
        onExited: code => {
            if (code !== 0) {
                root.reopen();
                return;
            }
            root.clear_gen++;
            root.clearing = true;
            root.stale_seq = root.list_seq;
            // No rows, so no card asks for a decode of a cleared entry while the picker waits for its fresh list.
            root.entries = [];
            root.pending = [];
            root.texts = {};
            root.images = {};
            root.finish_clear();
        }
    }

    Process {
        id: clear_cache_proc
        command: ["sh", "-c", "cd \"$1\" 2>/dev/null || exit 0; for f in *; do [ -f \"$f\" ] && rm -f -- \"$f\"; done; exit 0", "sh", root.cache_dir]
        onExited: {
            root.clearing = false;
            root.reopen();
        }
    }

    Process {
        id: delete_proc
        property var batch: []
        onExited: {
            const d = Object.assign({}, root.deleting);
            const after = root.list_seq + 1;
            for (const id of delete_proc.batch) d[id] = after;
            root.deleting = d;
            if (root.delete_queue.length > 0) Qt.callLater(root.flush_deletes);
            else root.start_list();
        }
    }

    preview: Component {
        Item {
            id: pane
            property var entry: null
            readonly property string text_value: pane.entry && pane.entry.kind === "text" ? (root.texts[pane.entry.id] !== undefined ? root.texts[pane.entry.id] : pane.entry.label) : ""
            readonly property string image_source: pane.entry && pane.entry.kind === "image" ? root.images[pane.entry.id] || "" : ""

            onEntryChanged: root.request(pane.entry, true)
            clip: true

            Text {
                anchors.fill: parent
                anchors.margins: 10
                visible: !!pane.entry && pane.entry.kind !== "image"
                text: pane.entry ? (pane.entry.kind === "text" ? pane.text_value : pane.entry.description) : ""
                textFormat: Text.PlainText
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                elide: Text.ElideRight
                color: pane.entry && pane.entry.kind === "text" && root.texts[pane.entry.id] !== undefined ? Style.text_fg : Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(-1)
            }

            Image {
                anchors.fill: parent
                anchors.margins: 6
                visible: pane.image_source !== ""
                source: pane.image_source
                sourceSize: Qt.size(width, height)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
        }
    }

    // An image's thumbnail, or a text clip's first lines; each card asks for its own decode as it comes on screen.
    card: Component {
        Item {
            id: card
            property var entry: ({})
            property var positions: []
            property bool selected: false
            readonly property bool is_image: card.entry.kind === "image"
            readonly property bool decoded: card.entry.kind === "text" && root.texts[card.entry.id] !== undefined
            readonly property string image_source: card.is_image ? root.images[card.entry.id] || "" : ""
            readonly property var lines: card.decoded ? root.texts[card.entry.id].replace(/^\s*\n/, "").split("\n").slice(0, 3) : [card.entry.kind === "text" ? card.entry.label || "" : card.entry.description || ""]

            onEntryChanged: root.request(card.entry, false)

            Image {
                anchors.fill: parent
                visible: card.is_image
                source: card.image_source
                sourceSize: Qt.size(width, height)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }

            Text {
                visible: card.is_image && card.image_source === ""
                anchors.centerIn: parent
                text: card.entry.label || ""
                textFormat: Text.PlainText
                color: Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(-3)
            }

            // A long first line wraps into the room the missing ones leave.
            Text {
                visible: !card.is_image
                width: parent.width
                text: card.lines.join("\n")
                textFormat: Text.PlainText
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                maximumLineCount: 3
                elide: Text.ElideRight
                color: card.decoded ? Style.text_fg : Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(-3)
            }
        }
    }

    // One line: a small thumbnail for an image, else the kind's icon, then the entry's first line and its details.
    row: Component {
        Item {
            id: line
            property var entry: ({})
            property var positions: []
            property bool selected: false
            readonly property bool is_image: line.entry.kind === "image"
            readonly property string image_source: line.is_image ? root.images[line.entry.id] || "" : ""
            readonly property string first_line: line.entry.kind === "text" && root.texts[line.entry.id] !== undefined ? root.texts[line.entry.id].replace(/^\s+/, "").split("\n")[0] : line.entry.label || ""

            onEntryChanged: root.request(line.entry, false)

            Item {
                id: thumb
                width: line.is_image ? Math.round(line.height * 1.6) : Style.px(20)
                height: line.height

                Image {
                    anchors.fill: parent
                    visible: line.is_image
                    source: line.image_source
                    sourceSize: Qt.size(width, height)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }

                // A font glyph, not the icon theme's, so the row looks the same without one installed.
                Text {
                    anchors.centerIn: parent
                    visible: !line.is_image || line.image_source === ""
                    text: line.is_image ? "\u{f03e}" : line.entry.kind === "binary" ? "\u{f471}" : "\u{f0f6}"
                    color: Style.text_muted
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Style.fs(0)
                }
            }

            Text {
                id: line_label
                anchors.left: thumb.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - x - (line.entry.description ? Style.px(160) : 0))
                elide: Text.ElideRight
                text: line.first_line
                textFormat: Text.PlainText
                color: line.entry.kind === "text" ? Style.text_fg : Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(-2)
            }

            Text {
                anchors.left: line_label.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: line.entry.description || ""
                textFormat: Text.PlainText
                color: Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(-4)
            }
        }
    }
}
