import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import qs.core
import qs.theme
import qs.features.bar
import qs.features.display
import qs.styles.snes.widgets as Snes
import qs.styles.ps1.widgets as Ps1
import qs.styles.ps2.widgets as Ps2
import qs.styles.oasis.widgets as Oasis
import qs.styles.modern.widgets as Modern
import qs.styles.neovim.widgets as Neovim
import qs.styles.reticle.widgets as Reticle
import qs.ui.effects
import qs.ui.frames
import qs.ui.gauges
import qs.features.voice
import qs.features.popups.frames

PanelWindow {
    id: root

    property string kind: "volume"
    property real level: 0
    property bool muted: false
    // The level before the 0-1 clamp, for gauges that show boost.
    property real raw_level: 0
    // The last change in percent points, for styles that show it.
    property int delta: 0
    // A level change takes the slot for its hide timer, then voxtype gets it back.
    property bool level_wanted: false
    property bool vox_wanted: false
    readonly property bool wanted: root.level_wanted || root.vox_wanted
    // Held through the hide animation so the frame does not switch content as it fades.
    property string content: "level"
    property string vox_phase: "recording"
    property real vox_started_ms: 0
    property real now_ms: 0
    // How far the OSD has come in, 0 to 1: the slide and fade floating, the drawer's growth out of the frame.
    property alias reveal: scaffold.progress
    property string held_screen_name: ""

    // Changes are ignored until a source has settled, so startup and sink switches stay quiet.
    property bool audio_armed: false
    property bool brightness_armed: false

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int slide: Style.px(10)

    readonly property int percent: {
        const raw = Math.round(root.level * 100);
        const snapped = Math.round(raw / 5) * 5;
        return Math.abs(raw - snapped) <= 1 ? snapped : raw;
    }

    readonly property bool showing_vox: root.content === "voxtype"
    // Metroid's volume meter is the visor level row with the default sink's live wave.
    readonly property bool visor_wave: Style.level_layout === "visor" && !root.showing_vox && root.kind === "volume"
    readonly property bool vox_recording: root.showing_vox && root.vox_phase === "recording"
    readonly property bool reticle_layout: Style.osd_layout === "reticle"
    readonly property bool banded: Style.show_title && Style.title_strip.a > 0 && !(root.console_osd && root.console_osd.untitled)
    readonly property bool hud_layout: Style.osd_layout === "hud" && !root.showing_vox
    // The "watch" art draws the voice states as well as the levels.
    readonly property var watch_entry: ({ art: watch_osd, hides: ["glyph", "meter", "percent"], framed: true, untitled: true })
    // Console OSD art picked by osd_layout, with the default parts it replaces.
    readonly property var console_osd: root.showing_vox ? (Style.osd_layout === "tile" ? { art: tile_vox_osd, hides: ["glyph", "meter", "percent"], framed: true, untitled: true } : root.reticle_layout ? { art: reticle_vox_osd, hides: ["glyph", "meter", "percent"], framed: true, untitled: false } : Style.osd_layout === "horizon" ? { art: horizon_vox_osd, hides: ["glyph", "meter", "percent"], framed: true, untitled: true } : Style.osd_layout === "watch" ? root.watch_entry : null) : ({
            rpg: { art: rpg_osd, hides: ["glyph", "meter", "percent"] },
            alert: { art: alert_osd, hides: ["glyph"] },
            glow: { art: glow_osd, hides: ["meter", "percent"], size: Style.px(84) },
            horizon: { art: horizon_osd, hides: ["glyph", "meter", "percent"], framed: true, untitled: true },
            tile: { art: tile_osd, hides: ["glyph", "meter", "percent"], framed: true, untitled: true },
            reticle: { art: reticle_osd, hides: ["glyph", "meter", "percent"], framed: true, untitled: false },
            watch: root.watch_entry
        })[Style.osd_layout] || null

    function replaced(part) {
        return !!root.console_osd && root.console_osd.hides.indexOf(part) >= 0;
    }

    readonly property string title: {
        const sep = root.reticle_layout ? " / " : " - ";
        if (root.showing_vox) return root.vox_phase.toUpperCase() + (VoxSessionState.active ? sep + VoxSessionState.label.toUpperCase() : "");
        if (root.reticle_layout && root.kind === "volume" && root.muted) return "VOLUME / MUTED";
        return root.kind.toUpperCase();
    }

    // Reticle's strip text at the right end: the voice phase, or the last volume change. Empty for every other layout.
    readonly property string readout: {
        if (!root.reticle_layout) return "";
        if (root.showing_vox) return root.vox_recording ? "LIVE" : "FROZEN";
        if (root.kind !== "volume" || root.delta === 0) return "";
        return (root.delta > 0 ? "+" : "") + root.delta + "%";
    }

    readonly property string elapsed: {
        const secs = Math.max(0, Math.floor((root.now_ms - root.vox_started_ms) / 1000));
        return Math.floor(secs / 60) + ":" + String(secs % 60).padStart(2, "0");
    }

    readonly property string glyph: {
        if (root.showing_vox) return root.vox_recording ? "󰍬" : "󰔟";
        if (root.kind === "brightness") return "󰃠";
        if (root.muted) return "";
        if (root.level <= 0.33) return "";
        if (root.level <= 0.66) return "";
        return "";
    }

    screen: Quickshell.screens.find(s => s.name === root.held_screen_name) || null
    visible: root.wanted || root.reveal > 0
    // Opposite the bar, clear of the popups that grow from it, unless Settings > Style > OSD edge pins a side edge.
    readonly property string edge: OsdSettings.edge_for(BarSettings.position_on(root.held_screen_name))
    readonly property bool vertical: root.edge === "left" || root.edge === "right"
    readonly property real screen_width: root.screen ? root.screen.width : 1920
    readonly property real screen_height: root.screen ? root.screen.height : 1080
    // No explicit exclusiveZone: even 0 overrides Ignore, so the frame's zones would push a drawer inward.
    exclusionMode: root.drawer ? ExclusionMode.Ignore : ExclusionMode.Normal
    // Floating, a side edge anchors to that side alone, which centres the pill along it; it rests the margin plus the slide in, as on top and bottom.
    anchors.top: root.drawer ? scaffold.place.anchor_top : root.edge === "top"
    anchors.bottom: root.drawer ? scaffold.place.anchor_bottom : root.edge === "bottom"
    anchors.left: root.drawer ? scaffold.place.anchor_left : root.edge === "left"
    anchors.right: root.drawer ? scaffold.place.anchor_right : root.edge === "right"
    margins.top: root.drawer ? scaffold.place.margin_top : Style.px(72)
    margins.bottom: root.drawer ? scaffold.place.margin_bottom : Style.px(72) - root.shadow_pad
    margins.left: root.drawer ? scaffold.place.margin_left : Style.px(72) - root.shadow_pad
    margins.right: root.drawer ? scaffold.place.margin_right : Style.px(72) - root.shadow_pad
    // Room around the frame for a soft shadow, so the window never clips it.
    readonly property int shadow_pad: !root.drawer && Style.frame_shadow.a > 0 ? Style.frame_drop : 0
    color: "transparent"
    implicitWidth: root.drawer ? scaffold.full.surface.width : frame.width + root.shadow_pad * 2 + (root.vertical ? root.slide : 0)
    // Floating frames set the title chip into the top border, half of it above the frame.
    readonly property bool float_title: !root.drawer && Style.border_title && Style.show_title
    readonly property real float_top: root.float_title ? Math.round(title_tab.height / 2) : 0
    // A hard shadow hangs below the frame: the slide room holds it on top/bottom, a side edge reserves it itself.
    readonly property int hard_drop: !root.drawer && Style.frame_drop > 0 && Style.frame_shadow.a === 0 ? Style.frame_drop : 0
    implicitHeight: root.drawer ? scaffold.full.surface.height : frame.height + (root.vertical ? root.hard_drop : root.slide) + root.shadow_pad + root.float_top
    mask: Region {}
    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // With the screen frame on the OSD is a plain-centre drawer on its edge (by default opposite the bar, like a centre
    // which-key, which it stacks above), flush on the seam; a screen without a frame layout keeps the floating pill and its gap.
    readonly property var screen_frame: root.screen ? ScreenFrames.layout_for(root.screen) : null
    readonly property bool drawer: scaffold.active
    readonly property bool from_bottom: root.edge === "bottom"
    readonly property real panel_width: frame.natural_width
    readonly property real panel_height: frame.natural_height
    // Lets the frame and the strip leave their lines out under the window, while it is mapped.
    DrawerWindowPublisher {
        screen_name: root.screen ? root.screen.name : ""
        rect: scaffold.window_rect
    }

    TransientDrawer {
        id: scaffold
        popup: true
        glow_fit_height: false
        screen_frame: root.screen_frame
        screen_name: root.screen ? root.screen.name : ""
        screen_width: root.screen_width
        screen_height: root.screen_height
        side: "center"
        edge: root.edge
        panel_width: root.panel_width
        panel_height: root.panel_height
        shown: root.visible
        window_width: root.width
        window_height: root.height
    }

    // Floating, the slide and fade ease on their own; a drawer runs the scaffold's animations, so a re-trigger mid-fold
    // reverses from where it is.
    Behavior on reveal {
        enabled: !root.drawer
        NumberAnimation { id: reveal_anim; duration: 140; easing.type: Easing.OutCubic }
    }

    // A change of edge or of frame while shown restarts from closed instead of sliding across.
    onDrawerChanged: root.restart_reveal()
    onEdgeChanged: root.restart_reveal()

    function restart_reveal() {
        scaffold.open_anim.stop();
        scaffold.close_anim.stop();
        root.reveal = 0;
        if (root.wanted) root.refresh();
    }

    // Showing with its slide-in and any console art's entrance (the alert "!" pop) done, for scripts that act once it is drawn.
    readonly property bool settled: root.wanted && root.reveal === 1 && !reveal_anim.running && !scaffold.open_anim.running
        && !(console_osd_loader.item && console_osd_loader.item.busy)
    readonly property string shown_what: root.showing_vox ? "voxtype" : root.kind

    function hold_screen() {
        if (root.visible) return;
        const mon = Hyprland.focusedMonitor;
        root.held_screen_name = mon ? mon.name : "";
    }

    function refresh() {
        if (root.level_wanted) root.content = "level";
        else if (root.vox_wanted) root.content = "voxtype";
        if (!root.drawer) {
            root.reveal = root.wanted ? 1 : 0;
        } else if (root.wanted) {
            scaffold.close_anim.stop();
            if (root.reveal < 1 && !scaffold.open_anim.running) scaffold.open_anim.start();
        } else {
            scaffold.open_anim.stop();
            if (root.reveal > 0 && !scaffold.close_anim.running) scaffold.close_anim.start();
        }
    }

    function show(new_kind, new_level, new_muted) {
        const prev = root.kind === new_kind ? root.level : new_level;
        root.kind = new_kind;
        root.level = Math.max(0, Math.min(1, new_level));
        root.raw_level = Math.max(0, new_level);
        root.muted = new_muted;
        root.delta = Math.round(root.level * 100) - Math.round(prev * 100);
        root.hold_screen();
        if (!root.level_wanted && Style.osd_layout === "alert" && console_osd_loader.item) console_osd_loader.item.pop();
        root.level_wanted = true;
        root.refresh();
        hide_timer.restart();
    }

    function voxtype_changed() {
        const active = VoxtypeState.recording || VoxtypeState.transcribing;
        if (active) {
            if (VoxtypeState.recording && (!root.vox_wanted || root.vox_phase !== "recording")) {
                root.vox_started_ms = Date.now();
                root.now_ms = root.vox_started_ms;
            }
            if (!VoxtypeState.recording && root.vox_phase === "recording") root.now_ms = Date.now();
            root.vox_phase = VoxtypeState.recording ? "recording" : "transcribing";
            root.hold_screen();
        }
        root.vox_wanted = active;
        root.refresh();
    }

    function audio_changed() {
        if (!root.audio_armed || !root.sink || !root.sink.audio) return;
        // The ducker's own volume writes are not the user's.
        if (VoxDuckState.ducked || duck_quiet.running) return;
        root.show("volume", root.sink.audio.volume, root.sink.audio.muted);
    }

    function brightness_changed() {
        if (!root.brightness_armed || !Backlight.has_device) return;
        root.show("brightness", Backlight.percent / 100, false);
    }

    function arm_audio() {
        root.audio_armed = false;
        audio_arm.restart();
    }

    function arm_brightness() {
        root.brightness_armed = false;
        brightness_arm.restart();
    }

    onSinkChanged: root.arm_audio()

    Component.onCompleted: {
        root.arm_audio();
        root.arm_brightness();
    }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink].filter(o => o)
    }

    Connections {
        target: root.sink
        function onReadyChanged() { root.arm_audio(); }
    }

    Connections {
        target: root.sink ? root.sink.audio : null
        function onVolumeChanged() { root.audio_changed(); }
        function onMutedChanged() { root.audio_changed(); }
    }

    Connections {
        target: VoxtypeState
        function onStateChanged() { root.voxtype_changed(); }
    }

    Connections {
        target: Backlight
        function onHas_deviceChanged() { root.arm_brightness(); }
        function onPercentChanged() { root.brightness_changed(); }
    }

    Timer {
        id: audio_arm
        interval: 800
        onTriggered: root.audio_armed = true
    }

    // The last volume event of a restore arrives after the journal is gone.
    Timer {
        id: duck_quiet
        interval: 400
    }

    Connections {
        target: VoxDuckState
        function onDuckedChanged() {
            if (!VoxDuckState.ducked) duck_quiet.restart();
        }
    }

    Timer {
        id: brightness_arm
        interval: 1500
        onTriggered: root.brightness_armed = true
    }

    Timer {
        id: hide_timer
        interval: 1500
        onTriggered: {
            root.level_wanted = false;
            root.refresh();
        }
    }

    Timer {
        interval: 1000
        triggeredOnStart: true
        repeat: true
        running: root.vox_recording && root.visible
        onTriggered: root.now_ms = Date.now()
    }

    TextMetrics {
        id: percent_metrics
        font.family: Style.number_font
        font.pixelSize: root.hud_layout ? Style.fs(5) : Style.font_size
        font.bold: Style.number_font !== Style.font_family
        text: "100%"
    }

    Rectangle {
        visible: root.hard_drop > 0
        x: frame.x
        y: frame.y + Style.frame_drop
        width: frame.width
        height: frame.height
        radius: frame.radius
        color: Style.pal.bg_shadow
        opacity: frame.opacity
    }

    Loader {
        active: !root.drawer && Style.frame_shadow.a > 0
        x: frame.x + 4
        y: frame.y + 4
        width: frame.width - 8
        height: frame.height
        opacity: frame.opacity
        sourceComponent: RectangularShadow {
            blur: root.shadow_pad
            radius: frame.radius
            color: Style.frame_shadow
        }
    }

    // The drawer's body uncovers the content as it grows; floating, this is the whole window and clips nothing.
    Item {
        id: clip_box
        x: root.drawer ? scaffold.body.x : 0
        y: root.drawer ? scaffold.body.y : 0
        width: root.drawer ? scaffold.body.width : root.width
        height: root.drawer ? scaffold.body.height : root.height
        clip: root.drawer

        StyledFrame {
            id: frame
            st: Style

            readonly property int pad_x: Style.px(16)
            readonly property int pad_y: Style.px(10)
            readonly property real top_rule: Style.frame_top_rule ? Style.accent_height : 0
            readonly property real band_height: Math.max(26, title_tab.height + 4)
            readonly property real header_height: !title_tab.visible ? 0 : root.banded ? frame.band_height + 4 + Style.inset_pad : root.float_title ? root.float_top : title_tab.height + frame.top_rule + Style.inset_pad

            // A drawer's content rides out with its far edge instead of staying put while the body uncovers it.
            x: root.drawer ? (root.edge === "left" ? clip_box.width - root.panel_width : 0) : root.shadow_pad + (root.edge === "left" ? root.slide * root.reveal : root.edge === "right" ? root.slide * (1 - root.reveal) : 0)
            y: root.drawer ? (root.vertical || root.from_bottom ? 0 : clip_box.height - root.panel_height) : root.float_top + (root.vertical ? 0 : root.slide * (1 - root.reveal))
            // A drawer cannot fade: the frame and its fillets would show through.
            opacity: root.drawer ? 1 : root.reveal
            drawer: root.drawer
            drawer_shape: scaffold.shape
            readonly property real natural_width: Math.max(body.implicitWidth + pad_x * 2, title_tab.visible ? title_tab.width + Style.inset_pad * 2 : 0)
            readonly property real natural_height: header_height + body.implicitHeight + pad_y * 2 + Style.slant_room
            width: root.drawer && !root.vertical ? scaffold.body.width : frame.natural_width
            height: frame.natural_height
            // Sized console art makes the frame near square, where a pill radius would round it into a circle; framed art keeps the frame radius.
            radius: Style.rounded && !Style.frame_visor && !(root.console_osd && (root.console_osd.size || root.console_osd.framed)) ? height / 2 : Style.frame_radius
            island_color: Style.pal.bg_core
            glow_fit_height: false

            Loader {
                active: root.banded
                x: Style.inset_pad + Style.frame_border_width
                y: x
                width: frame.width - x * 2
                height: frame.band_height
                sourceComponent: TitleStrip {
                    title: root.title
                    readout_value: root.readout
                    closable: false
                }
            }

            Rectangle {
                id: title_tab
                visible: Style.show_title && !(root.console_osd && root.console_osd.untitled)
                opacity: root.banded || root.float_title ? 0 : 1
                x: (Style.fade_fills || Style.rounded ? frame.radius : 0) + Style.inset_pad
                y: (Style.fade_fills ? Style.frame_border_width : 0) + frame.top_rule + Style.inset_pad
                width: Style.fade_fills ? Math.max(title_text.implicitWidth + 20, body.implicitWidth + frame.pad_x * 2 - frame.radius * 2) : title_text.implicitWidth + 20
                height: title_text.implicitHeight + 4
                color: Style.fade_fills ? "transparent" : Style.title_bg

                FadeFill {
                    visible: Style.fade_fills
                    fill: Style.title_bg
                }

                Text {
                    id: title_text
                    anchors.centerIn: Style.fade_fills ? undefined : parent
                    x: 10
                    y: (parent.height - height) / 2
                    text: Style.title_prefix + Style.title_text(root.title) + Style.title_suffix
                    color: Style.title_fg
                    font.family: Style.title_font_family
                    font.pixelSize: Style.title_size > 0 ? Style.title_size : Style.fs(-2)
                    font.weight: Style.title_weight > 0 ? Style.title_weight : Style.title_font_family === Style.font_family ? Font.Bold : Font.Normal
                    font.letterSpacing: Style.title_spacing
                }
            }

            Loader {
                active: root.float_title
                x: 12
                y: -root.float_top
                sourceComponent: Neovim.BorderTitle {
                    title: Style.title_text(root.title)
                }
            }

            RowLayout {
                id: body
                x: frame.pad_x
                y: frame.header_height + frame.pad_y
                spacing: Style.px(10)

                Loader {
                    id: console_osd_loader
                    active: !!root.console_osd
                    visible: active
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: root.console_osd && root.console_osd.size ? root.console_osd.size : -1
                    Layout.preferredHeight: root.console_osd && root.console_osd.size ? root.console_osd.size : -1
                    sourceComponent: root.console_osd ? root.console_osd.art : null
                }

                Text {
                    visible: !root.replaced("glyph")
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: Theme.glyph_size + 4
                    horizontalAlignment: Text.AlignHCenter
                    text: root.glyph
                    color: !root.showing_vox ? Style.pal.primary : root.vox_recording ? Style.pal.label : Style.pal.warning
                    opacity: !root.showing_vox && root.muted ? 0.5 : 1
                    font.family: Theme.font_family
                    font.pixelSize: Theme.glyph_size
                }

                Item {
                    visible: !root.replaced("meter")
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: root.showing_vox ? Style.px(260) : Style.px(180)
                    Layout.preferredHeight: root.showing_vox ? Style.px(44) : root.visor_wave ? Style.px(24) : meter.implicitHeight

                    Modern.CapsuleSlider {
                        visible: root.visor_wave
                        width: parent.width
                        height: parent.height
                        value: root.level
                        muted: root.muted
                        interactive: false
                        show_readout: false
                        node: root.sink
                        peaks_on: root.visor_wave && root.wanted && root.visible && PowerSource.on_ac
                    }

                    Meter {
                        id: meter
                        // Volume OSD matches the Volume popup's art (hearts on NES); brightness keeps its own.
                        art_key: root.kind === "volume" ? "volume" : "osd"
                        visible: !root.showing_vox && !root.visor_wave
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        value: root.showing_vox ? 0 : root.level
                        hot_from: root.showing_vox ? 1 : 0.9
                        opacity: !root.showing_vox && root.muted ? 0.35 : 1
                    }

                    Waveform {
                        id: waveform
                        visible: root.showing_vox
                        anchors.fill: parent
                        frozen: !root.vox_recording
                        running: root.showing_vox && root.visible && !root.replaced("meter")
                        sample: n => VoxtypeAudioState.averages(n)
                        gain: VoxtypeAudioState.gain
                    }
                }

                Text {
                    visible: !root.replaced("percent")
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: percent_metrics.width
                    horizontalAlignment: Text.AlignRight
                    text: root.showing_vox ? root.elapsed : root.percent + "%"
                    color: root.showing_vox && !root.vox_recording ? Style.pal.warning : !root.showing_vox && root.muted ? Style.text_muted : root.hud_layout ? Style.text_primary : Style.pal.fg
                    font.family: Style.number_font
                    font.pixelSize: percent_metrics.font.pixelSize
                    font.bold: Style.number_font !== Style.font_family
                }
            }

            Component {
                id: rpg_osd
                Snes.SnesOsd {
                    level: root.level
                    percent: root.percent
                    muted: root.muted
                }
            }

            Component {
                id: alert_osd
                Ps1.AlertMark {
                    size: Theme.glyph_size + 10
                    opacity: root.muted ? 0.5 : 1
                }
            }

            Component {
                id: horizon_osd
                Oasis.HorizonOsd {
                    level: root.level
                    percent: root.percent
                    muted: root.muted
                    glyph: root.glyph
                    label: root.kind === "brightness" ? "Brightness" : root.muted ? "Muted" : "Volume"
                    detail: root.kind === "brightness" ? "Backlight" : root.sink ? root.sink.description || root.sink.name : ""
                    wave: root.kind === "volume"
                    node: root.sink
                    peaks_on: root.wanted && root.visible && PowerSource.on_ac
                }
            }

            Component {
                id: horizon_vox_osd
                Oasis.HorizonOsd {
                    glyph: root.glyph
                    label: root.vox_recording ? "Recording" : "Transcribing"
                    // The card has no title strip, so an open voice session is named here.
                    detail: VoxSessionState.active ? VoxSessionState.label : "Microphone"
                    vox_phase: root.vox_phase
                    elapsed: root.elapsed
                    wave_running: root.showing_vox && root.visible
                    sample: n => VoxtypeAudioState.averages(n)
                    gain: VoxtypeAudioState.gain
                }
            }

            Component {
                id: watch_osd
                HealthOsd {
                    kind: root.kind
                    level: root.raw_level
                    muted: root.muted
                    vox_phase: root.showing_vox ? root.vox_phase : ""
                    elapsed: root.elapsed
                    session: VoxSessionState.active ? VoxSessionState.label : ""
                    live: root.vox_recording && root.visible
                    sample: n => VoxtypeAudioState.averages(n)
                    gain: VoxtypeAudioState.gain
                }
            }

            Component {
                id: tile_osd
                Modern.TileOsd {
                    kind: root.kind
                    level: root.level
                    percent: root.percent
                    muted: root.muted
                    glyph: root.glyph
                    device: root.kind === "volume" && root.sink ? root.sink.description || root.sink.name : ""
                    node: root.sink
                    peaks_on: root.wanted && root.visible && PowerSource.on_ac
                }
            }

            Component {
                id: tile_vox_osd
                Modern.VoxTileOsd {
                    recording: root.vox_recording
                    session: VoxSessionState.active ? VoxSessionState.label : ""
                    elapsed: root.elapsed
                    glyph: "󰍬"
                    running: root.showing_vox && root.visible
                    sample: n => VoxtypeAudioState.averages(n)
                    gain: VoxtypeAudioState.gain
                }
            }

            Component {
                id: reticle_osd
                Reticle.SheetOsd {
                    level: root.level
                    muted: root.muted && root.kind === "volume"
                    number: root.muted && root.kind === "volume" ? "MUTE" : root.percent + "%"
                    label: root.kind === "brightness" ? "Backlight" : root.sink ? root.sink.description || root.sink.name : ""
                    centre_label: root.kind === "volume" && root.sink ? root.sink.nickname : ""
                    chip: root.muted && root.kind === "volume" ? "MUTED" : root.percent >= 100 ? "MAX" : ""
                    icon: Component {
                        BarIcon {
                            name: root.kind === "volume" ? "volume" : ""
                            variant: root.muted ? "muted" : root.level <= 0.33 ? "low" : root.level <= 0.66 ? "mid" : "high"
                            glyph: root.glyph
                            font_family: Theme.font_family
                            glyph_size: Style.px(26)
                            tint: root.muted ? Theme.theme_label : Style.text_accent
                        }
                    }
                }
            }

            Component {
                id: reticle_vox_osd
                Reticle.SheetOsd {
                    level: 0
                    warm: !root.vox_recording
                    number: root.elapsed
                    label: "Last recording"
                    wave_label: "Newest right"
                    centre_label: "Working"
                    icon: Component {
                        BarIcon {
                            name: root.vox_recording ? "voxtype" : "keeptabs"
                            variant: root.vox_recording ? "idle" : "wait"
                            glyph: root.glyph
                            font_family: Theme.font_family
                            glyph_size: root.vox_recording ? Style.px(20) : Style.px(26)
                            tint: root.vox_recording ? Style.text_accent : Theme.warning
                        }
                    }
                    wave: root.vox_recording
                    sample: n => VoxtypeAudioState.averages(n)
                    gain: VoxtypeAudioState.gain
                    wave_running: root.showing_vox && root.visible
                    sweep: root.showing_vox && !root.vox_recording && root.visible
                }
            }

            Component {
                id: glow_osd
                Ps2.GlowRing {
                    value: root.level
                    label: String(root.percent)
                    caption: root.muted ? "Muted" : ""
                    dimmed: root.muted
                }
            }

            overlay: Rectangle {
                visible: Style.frame_top_rule && !root.drawer
                x: frame.radius
                width: frame.width - frame.radius * 2
                height: frame.top_rule
                color: Style.accent_color
            }
        }
    }
}
