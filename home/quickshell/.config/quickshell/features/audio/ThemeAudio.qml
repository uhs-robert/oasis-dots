pragma Singleton
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.core
import qs.features.lock
import qs.theme
import qs.features.lock.skins.sound

// UI and notification sounds from one effects pack (a styles/<style>/sounds/ or sounds/<extra pack>/ directory, or an imported game), the style's own unless the user picks one; ~/.local/share/quickshell/sounds/<pack>/ wins file by file, and its <style>/ is the only source of lock and login music. Saved in audio.json under the state dir.
Singleton {
    id: root

    readonly property bool ui: store.values.ui
    readonly property bool notify: store.values.notify
    readonly property bool music: store.values.music
    // The Audio settings page is open: it previews sounds and lists packs even with every category off.
    property int settings_open: 0
    readonly property bool packs_wanted: root.ui || root.notify || root.music || root.settings_open > 0
    readonly property real music_volume: store.values.music_volume
    readonly property real fx_volume: store.values.fx_volume
    // The user's pack for every style; "" follows the style (its preset, else its own).
    readonly property string choice: store.values.pack
    // The lock host sets this while the session is locked.
    property bool lock_active: false
    // The lock host clears this until a key press; lock music fades out with it.
    property bool lock_armed: true
    property real music_level: root.lock_armed ? 1 : 0
    Behavior on music_level { NumberAnimation { duration: 800 } }

    readonly property var kinds: ["cursor", "confirm", "cancel", "notify", "error", "lock", "unlock", "alarm"]
    // A pack without one of these plays the other kind instead; lock and unlock have none and stay silent.
    readonly property var fallbacks: ({ error: "cancel", alarm: "notify" })
    // No pack ships an alarm, so it is the pack's closest sound: notify unless named here. Keyed by the pack the
    // sound comes from: the chosen one, or the style's own under a game pack that lacks the stand-in.
    readonly property var alarm_stand_ins: ({ goldeneye: "lock" })
    // Rings when the pack has nothing to play, or is not loaded because interface and notification sounds are off.
    readonly property string default_alarm_url: Qt.resolvedUrl("../../sounds/alarm.ogg")
    readonly property var volumes: [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]
    readonly property string data_dir: Paths.data_dir
    readonly property string user_dir: root.data_dir + "/sounds"
    // Game packs, offered once imported; names maps a kind to the file base, and a kind left out uses the style's own sound.
    readonly property var games: ({
            "game:ff7": { label: "FFVII", replaces: "ff7", dir: "file://" + root.data_dir + "/ff7-audio", legacy_dir: Qt.resolvedUrl("../lock/skins/ff7/audio"), names: { cursor: "cursor", confirm: "cursor", cancel: "cancel", error: "buzzer" } },
            "game:mgs2": { label: "MGS2 (imported)", dir: "file://" + root.data_dir + "/mgs2-audio", names: { cursor: "select", confirm: "submit", cancel: "back", error: "error" } },
            "game:ocarina": { label: "Ocarina", dir: "file://" + root.data_dir + "/ocarina-audio", names: { cursor: "move", confirm: "decide", cancel: "cancel", notify: "letter", error: "error" } }
        })
    // Shipped packs that belong to no style.
    readonly property var extra_packs: ({ mgs2: { label: "MGS2" } })
    // The style's default pack when it is not its own; peak borrows reticle's until the swap renames the folder.
    readonly property var presets: ({ ff7: "game:ff7", peak: "reticle" })
    readonly property var game_urls: {
        const out = {};
        for (let i = 0; i < game_dirs.count; i++) {
            const dir = game_dirs.objectAt(i);
            if (dir && dir.urls) out[dir.key] = dir.urls;
        }
        return out;
    }
    readonly property var imported_games: Object.keys(root.game_urls).filter(key => Object.keys(root.game_urls[key]).length > 0)
    readonly property string music_name: Style.lock_name in Style.styles ? Style.lock_name : Style.saved_name
    // These lock skins bring their own music.
    readonly property var own_music_skins: Object.keys(Style.lock_skins).filter(key => Style.lock_skins[key].own_music)
    readonly property bool own_music: root.own_music_skins.indexOf(Style.lock_name) >= 0
    readonly property bool music_on: root.lock_active && root.music && Style.lock_music && !root.own_music
    readonly property string music_url: music_pack.find("music", ["ogg", "wav", "mp3"])

    // The login screen's own pack, and the music file to hand the greeter ("" when off, or the skin brings its own).
    readonly property string login_skin: LoginSettings.resolved_screen
    readonly property string login_name: root.login_skin in Style.styles ? root.login_skin : Style.saved_name
    readonly property string login_music_path: {
        if (!root.music || !LoginSettings.resolved_music || root.own_music_skins.indexOf(root.login_skin) >= 0) return "";
        return login_pack.find("music", ["ogg", "wav", "mp3"]).replace(/^file:\/\//, "");
    }

    // A FolderListModel keeps its old rows when pointed at a missing folder, so rows from elsewhere are dropped.
    function listing(model) {
        const out = {};
        if (!model) return out;
        const prefix = String(model.folder).replace(/\/?$/, "/");
        for (let i = 0; i < model.count; i++) {
            const url = String(model.get(i, "fileUrl"));
            if (url.startsWith(prefix)) out[model.get(i, "fileName")] = url;
        }
        return out;
    }

    // Where a shipped pack lives: a style's own folder, except an extra pack, which belongs to no style.
    function pack_dir(name) {
        if (name in root.extra_packs) return Qt.resolvedUrl("../../sounds/" + name);
        return Qt.resolvedUrl("../../styles/" + name + "/sounds"); // qs-path: optional a style without a pack plays silence
    }

    function valid_pack(name) {
        return Style.names.indexOf(name) >= 0 || name in root.extra_packs || root.imported_games.indexOf(name) >= 0;
    }

    function default_pack(style_name) {
        return root.presets[style_name] || style_name;
    }

    // The pack a style really uses: the user's choice, else its preset, else its own.
    function pack_for(style_name) {
        for (const name of [root.choice, root.default_pack(style_name)]) {
            if (name && root.valid_pack(name)) return name;
        }
        return style_name;
    }

    // "" is follow the style; an imported game hides the style pack it replaces, and peak has no folder to pick until the swap.
    function pack_options() {
        const hidden = root.imported_games.map(key => root.games[key].replaces).filter(name => name);
        return [""].concat(Style.names.filter(name => hidden.indexOf(name) < 0 && name !== "peak"), Object.keys(root.extra_packs), root.imported_games);
    }

    function pack_label(name) {
        const pack = root.games[name] || root.extra_packs[name];
        return pack ? pack.label : Style.label(name);
    }

    function set_flag(name, on) {
        if (["ui", "notify", "music"].indexOf(name) < 0) return;
        store.set_key(name, on);
    }

    function set_volume(name, value) {
        if (["music_volume", "fx_volume"].indexOf(name) < 0 || root.volumes.indexOf(value) < 0) return false;
        store.set_key(name, value);
        return true;
    }

    function set_pack(name) {
        if (name !== "" && !root.valid_pack(name)) return false;
        store.set_key("pack", name);
        return true;
    }

    // Plays cursor, confirm, cancel or notify when its category is on.
    function play(kind) {
        if (kind === "notify" ? !root.notify : !root.ui) return;
        root.preview(kind);
    }

    // Lock screen cues; a skin with its own audio plays its own.
    function play_lock(kind) {
        if (!root.own_music) root.play(kind);
    }

    readonly property string fx_node_name: "quickshell-fx"
    property int voice: 0
    property real played_at: 0

    // Timers and reminders ring with this whatever the category switches say: an alarm nobody hears is useless.
    function play_alarm() {
        root.preview("alarm");
    }

    function sound_url(kind) {
        const exts = ["wav", "ogg"];
        if (kind === "alarm") {
            const style_stand_in = ui_pack.game ? root.alarm_stand_ins[Style.saved_name] : "";
            const stand_in = root.alarm_stand_ins[ui_pack.choice] || style_stand_in || root.fallbacks.alarm;
            return ui_pack.find("alarm", exts) || ui_pack.find(stand_in, exts) || ui_pack.find(root.fallbacks.alarm, exts) || root.default_alarm_url;
        }
        return ui_pack.find(kind, exts) || (root.fallbacks[kind] ? ui_pack.find(root.fallbacks[kind], exts) : "");
    }

    function preview(kind) {
        const url = root.sound_url(kind);
        const now = Date.now();
        if (url === "" || now - root.played_at < 30) return;
        root.played_at = now;
        // application.name keeps the effects from sharing a saved level with other pw-play streams. state.restore-props = false stops WirePlumber restoring (and saving) this stream's volume, which once stuck at 0.000064 and silenced every sound; --volume is the only source of the level.
        voices.objectAt(root.voice).play(["pw-play", "-P", "{ node.name = " + root.fx_node_name + ", application.name = " + root.fx_node_name + ", state.restore-props = false }", "--volume", String(root.fx_volume), decodeURIComponent(String(url).replace(/^file:\/\//, ""))]);
        root.voice = (root.voice + 1) % voices.count;
    }


    component Pack: Item {
        id: pack

        property string style_name: ""
        property string user_dir: ""
        property string choice: ""
        property bool active: true
        readonly property var game: root.games[pack.choice] || null

        readonly property var shipped_urls: root.listing(shipped.item)
        readonly property var user_urls: root.listing(mine.item)
        readonly property var chosen_urls: pack.game ? (root.game_urls[pack.choice] || ({})) : root.listing(other.item)

        // The user's files beat the chosen pack, which beats the style's own.
        function find(base, exts) {
            const chosen_base = pack.game ? pack.game.names[base] : base;
            for (const [set, name] of [[pack.user_urls, base], [pack.chosen_urls, chosen_base], [pack.shipped_urls, base]]) {
                if (!name) continue;
                for (const ext of exts) {
                    if (set[name + "." + ext]) return set[name + "." + ext];
                }
            }
            return "";
        }

        Loader {
            id: shipped
            active: pack.active
            sourceComponent: FolderListModel {
                folder: root.pack_dir(pack.style_name || "none")
                nameFilters: ["*.wav", "*.ogg", "*.mp3"]
                showDirs: false
            }
        }

        Loader {
            id: mine
            active: pack.active
            sourceComponent: FolderListModel {
                // A game pack takes no overrides; otherwise they belong to the chosen pack.
                folder: "file://" + pack.user_dir + "/" + (pack.game ? "none" : pack.choice || pack.style_name || "none")
                nameFilters: ["*.wav", "*.ogg", "*.mp3"]
                showDirs: false
            }
        }

        Loader {
            id: other
            active: pack.active
            sourceComponent: FolderListModel {
                folder: root.pack_dir(!pack.game && pack.choice ? pack.choice : "none")
                nameFilters: ["*.wav", "*.ogg", "*.mp3"]
                showDirs: false
            }
        }
    }

    Instantiator {
        id: game_dirs
        model: root.packs_wanted ? Object.keys(root.games) : []
        delegate: QtObject {
            id: game_dir
            required property string modelData
            readonly property string key: game_dir.modelData
            readonly property var primary_urls: root.listing(primary)
            readonly property var urls: Object.keys(game_dir.primary_urls).length > 0 ? game_dir.primary_urls : root.listing(legacy)

            readonly property FolderListModel primary: FolderListModel {
                folder: root.games[game_dir.modelData].dir
                nameFilters: ["*.wav", "*.ogg", "*.mp3"]
                showDirs: false
            }

            readonly property FolderListModel legacy: FolderListModel {
                folder: root.games[game_dir.modelData].legacy_dir || root.pack_dir("none") // "none" is the no-pack sentinel, never a folder
                nameFilters: ["*.wav", "*.ogg", "*.mp3"]
                showDirs: false
            }
        }
    }

    Pack { id: ui_pack; active: root.ui || root.notify || root.settings_open > 0; user_dir: root.user_dir; style_name: Style.saved_name; choice: root.pack_for(Style.saved_name) }
    Pack { id: login_pack; active: root.music; user_dir: root.user_dir; style_name: root.login_name }
    Pack { id: music_pack; active: root.music_on; user_dir: root.user_dir; style_name: root.music_on ? root.music_name : "" }

    // One pw-play per effect, a few at once: an idle mpv opened a new stream per file and dropped short or fast-repeated sounds.
    Instantiator {
        id: voices
        model: 4
        delegate: Process {
            id: voice_proc
            property var next: null

            function play(command) {
                if (voice_proc.running) {
                    voice_proc.next = command;
                    voice_proc.signal(15);
                    return;
                }
                voice_proc.command = command;
                voice_proc.running = true;
            }

            onExited: {
                if (!voice_proc.next) return;
                voice_proc.command = voice_proc.next;
                voice_proc.next = null;
                voice_proc.running = true;
            }
        }
    }

    MpvProcess {
        wanted: root.music_on && root.music_url !== "" && (root.lock_armed || root.music_level > 0)
        args: ["--loop-file=inf", root.music_url]
        volume: root.music_volume * root.music_level
    }

    JsonStore {
        id: store
        path: Paths.state_dir + "/audio.json"
        defaults: ({ ui: false, notify: false, music: false, music_volume: 0.5, fx_volume: 0.5, pack: "" })
        // `volume`, the one level the file held before music and effects were split, is read here and not kept: it is
        // listed as known so a save drops it instead of carrying it as an extra.
        known_keys: ["ui", "notify", "music", "music_volume", "fx_volume", "pack", "volume"]
        // A field that fails its check keeps the value it has now, as the loader always did.
        validate: raw => {
            const music_saved = raw.music_volume !== undefined ? raw.music_volume : raw.volume;
            const fx_saved = raw.fx_volume !== undefined ? raw.fx_volume : raw.volume;
            const pack_ok = typeof raw.pack === "string" && (Style.names.indexOf(raw.pack) >= 0 || raw.pack in root.extra_packs || raw.pack in root.games);
            return {
                ui: raw.ui === true,
                notify: raw.notify === true,
                music: raw.music === true,
                music_volume: root.volumes.indexOf(music_saved) >= 0 ? music_saved : root.music_volume,
                fx_volume: root.volumes.indexOf(fx_saved) >= 0 ? fx_saved : root.fx_volume,
                pack: pack_ok ? raw.pack : root.choice
            };
        }
    }
}
