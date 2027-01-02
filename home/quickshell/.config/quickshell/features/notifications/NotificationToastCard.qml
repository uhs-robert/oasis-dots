import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import qs.theme
import qs.styles.nes.widgets as Nes
import qs.styles.goldeneye.widgets as Goldeneye
import qs.styles.ps1.widgets as Ps1
import qs.styles.modern.widgets as Modern
import qs.styles.neovim.widgets as Neovim
import qs.styles.reticle.widgets as Reticle
import qs.styles.snes.widgets as Snes
import qs.ui.effects
import qs.ui.frames
import qs.ui.menu
import qs.features.popups.frames
import "ToastExtent.js" as ToastExtent

Rectangle {
    id: root

    property var entry: null
    property bool selected: false
    property int focused_action: -1
    // Set when the card sits in the toast drawer (NotificationToasts.qml): the drawer's own growth is the entrance, so
    // the card skips its arrival art and shows at once.
    property bool in_drawer: false
    // The drawer is growing or folding, or the card is sliding to a new place; see `reconcile_hover`.
    property bool moving: false

    // The stack's side of a floating card's motion (NotificationToasts.qml). `motion` is a key of ToastExtent.MOTIONS, or
    // "" for a card that plays its arrival and its fade by itself.
    property string motion: ""
    property real full_width: 400
    property bool on_screen: false
    property bool leaving: false
    // Plays once the card has finished leaving.
    signal gone
    // Waiting for its place to clear, or for the window, and not drawn yet.
    property bool due: false
    // What it takes of the stack, its gap included.
    readonly property real room: (root.implicitHeight + ToastExtent.SPACING) * (1 - root.folded)
    readonly property alias click_region: input_region

    property bool hover_held: false
    readonly property bool highlighted: root.selected || hover_handler.hovered
    readonly property var notification: root.entry ? root.entry.notification : null
    // A Dragon Quest window; toast_enter "type" types its summary out once.
    readonly property bool dq: Style.card_layout === "dq"
    readonly property bool oasis: Style.card_layout === "oasis"
    readonly property bool tile: Style.card_layout === "tile"
    // An nvim-notify window: border and title line in the level color.
    readonly property bool notify: Style.card_layout === "notify"
    // A mini bracket popup with keyed buttons (styles/reticle/widgets/ReticleToast.qml); it draws the whole card face.
    readonly property bool reticle: Style.card_layout === "reticle"
    // The notifications popup's blue speech box and its pixel-ringed text box.
    readonly property bool dialogue: Style.card_layout === "dialogue"
    readonly property bool pixel: Style.card_layout === "pixel"
    // Card layouts that draw their own surface behind the toast.
    readonly property bool own_surface: root.dq || root.oasis || root.tile || root.reticle || root.dialogue || root.pixel
    // Surfaces drawn in the drawer too, where they stand in for its rules and hover outline.
    readonly property bool drawer_face: root.dq || root.dialogue || root.pixel
    // Surfaces that replace the shading and rules a boxed card lays over itself.
    readonly property bool covers_chrome: root.dialogue || root.pixel
    readonly property bool critical: root.notification !== null && root.notification.urgency === NotificationUrgency.Critical
    readonly property int head_room: head.item ? head.item.room : 0
    // The speech box is inset for its drop shadow and hand cursor.
    readonly property int speech_indent: root.dialogue ? 12 : 0
    // Its floating face has no urgency text, so the frame itself has to carry the critical cue.
    readonly property bool oasis_critical: root.oasis && root.critical
    property real typed: 1
    readonly property string summary: root.notification ? root.notification.summary : ""
    readonly property string app_name: root.notification ? root.notification.appName : ""

    readonly property var actions: {
        if (!root.notification || !root.notification.actions) return [];
        const list = [];
        for (let i = 0; i < root.notification.actions.length; i++) {
            if (root.notification.actions[i].identifier !== "default") list.push(root.notification.actions[i]);
        }
        return list;
    }

    readonly property color accent: {
        if (!root.notification) return Style.text_dim;
        if (root.notification.urgency === NotificationUrgency.Critical) return Style.pal.error;
        if (root.notification.urgency === NotificationUrgency.Low) return Style.text_dim;
        return root.notify ? Style.pal.info : Style.text_primary;
    }

    readonly property string urgency_tag: {
        if (!root.notification) return "";
        if (Style.toast_mission) return root.notification.urgency === NotificationUrgency.Critical ? " · MISSION CRITICAL" : root.notification.urgency === NotificationUrgency.Low ? "" : " · INCOMING";
        if (root.notification.urgency === NotificationUrgency.Critical) return " !! critical";
        if (root.notification.urgency === NotificationUrgency.Low) return " · low";
        return "";
    }

    readonly property int text_style: Style.glow ? Text.Outline : Style.text_shadow.a > 0 ? Text.Raised : Text.Normal
    readonly property color glow_color: Style.glow ? Qt.alpha(Style.pal.primary, 0.3) : Style.text_shadow

    property int time_tick: 0
    readonly property string relative_time: {
        void root.time_tick;
        if (!root.entry) return "";
        const s = Math.max(0, Math.floor((Date.now() - root.entry.time) / 1000));
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        return Math.floor(s / 3600) + "h";
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: root.time_tick += 1
    }

    implicitHeight: root.reticle ? reticle_face.implicitHeight : layout.implicitHeight + (root.tile ? 28 : 16) + Style.inset_pad * 2 + Style.slant_room + root.head_room + (root.dialogue ? 3 : 0)
    radius: root.in_drawer ? 0 : root.tile ? Style.frame_radius : root.notify ? 6 : Style.radius(8)
    color: root.in_drawer && !root.drawer_face ? (root.selected ? Qt.alpha(Style.pal.bg_surface, 0.6) : "transparent") : Style.frame_visor || Style.custom_frame || root.own_surface ? "transparent" : Style.boxed_cards
        ? (root.selected ? Qt.tint(Style.frame_color, Qt.alpha(Style.caret_color, 0.08)) : Style.frame_color)
        : (root.selected ? Style.pal.bg_surface : Style.pal.bg_mantle)
    border.width: root.in_drawer ? 0 : Style.frame_visor || Style.custom_frame || root.own_surface ? 0 : root.highlighted && !Style.boxed_cards ? 2 : 1
    border.color: root.highlighted ? Style.pal.secondary : root.light_up(root.notify ? Qt.tint(Style.frame_color, Qt.alpha(root.accent, 0.7)) : Style.boxed_cards ? root.accent : Style.pal.border)
    clip: true
    // Drawn into a texture while it is scaled, or its 1 px border shimmers from frame to frame.
    layer.enabled: root.motion === "drift" && enter_zoom.xScale !== 1
    layer.smooth: true
    enabled: !root.leaving

    x: root.cut_left
    y: root.place_y + root.behind + root.cut_top
    width: Math.max(0, root.full_width - root.cut_left - root.cut_right)
    height: Math.max(0, root.implicitHeight - root.cut_top - root.cut_bottom)

    Region {
        id: input_region
        readonly property bool live: !root.leaving && !root.due
        x: root.x
        y: root.y
        width: input_region.live ? root.width : 0
        height: input_region.live ? root.height : 0
    }

    // How much of the card's box is not drawn on each side. The box itself shrinks, rather than a clip or a scale over
    // it, so the frame keeps its line width and corners at every size; the content stays put.
    readonly property real cut_left: Math.min(root.full_width, Math.max(root.cut_right, Math.round(Math.round(root.full_width * (1 - root.uncovered) / metrics.averageCharacterWidth) * metrics.averageCharacterWidth)))
    readonly property real cut_right: Math.round(root.full_width * (1 - root.opened) / 2)
    readonly property real cut_top: Math.round(root.implicitHeight * (1 - root.opened) / 2)
    readonly property real cut_bottom: root.cut_top + Math.round(root.implicitHeight * root.folded)
    // How far it is open from its middle, 0 to 1.
    property real opened: 1
    // How far it is open from its right edge, by character cells, 0 to 1.
    property real uncovered: 1
    // How far its place has closed over it, 0 to 1.
    property real folded: 0
    // Only the frame shows.
    property bool empty: false
    // How much light the frame and the text still hold, 1 to 0.
    property real lit: 0

    FontMetrics {
        id: metrics
        font.family: Style.font_family
        font.pixelSize: Style.font_size
    }

    function light_up(color) {
        return root.lit > 0 ? Qt.tint(color, Qt.alpha(Style.pal.primary_light, root.lit)) : color;
    }

    // Where the stack wants it, and how far it still is from there.
    property real place_y: 0
    property real distance: 0
    readonly property real behind: root.motion === "cells" ? ToastExtent.stepped(root.distance, slide.from, metrics.height) : root.distance
    property bool placed: false
    readonly property alias sliding: slide.running

    function stop_sliding() {
        slide.stop();
        root.distance = 0;
    }

    onOn_screenChanged: if (!root.on_screen) root.stop_sliding()

    function move_to(y, slides) {
        if (root.placed && slides && root.on_screen && root.motion !== "" && y !== root.place_y) {
            slide.from = root.place_y + root.behind - y;
            root.distance = slide.from;
            slide.restart();
        }
        root.place_y = y;
        root.placed = true;
    }

    NumberAnimation {
        id: slide
        readonly property var move: ToastExtent.MOTIONS[root.motion] || null
        target: root
        property: "distance"
        to: 0
        duration: slide.move ? slide.move.push : 0
        easing.type: slide.move ? Easing[slide.move.ease] : Easing.Linear
    }

    // By motion: [arrival, leaving].
    readonly property var motion_anims: ({
        window: [window_enter, window_leave],
        hud: [hud_enter, hud_leave],
        drift: [drift_enter, drift_leave],
        cells: [cells_enter, cells_leave]
    })

    // Opens from its middle, empty, and is filled in the frame it is full size; closes the same way.
    SequentialAnimation {
        id: window_enter
        PropertyAction { target: root; property: "empty"; value: true }
        NumberAnimation { target: root; property: "opened"; from: 0.05; to: 1; duration: 150; easing.type: Easing.OutQuad }
        PropertyAction { target: root; property: "empty"; value: false }
    }
    SequentialAnimation {
        id: window_leave
        PropertyAction { target: root; property: "empty"; value: true }
        NumberAnimation { target: root; property: "opened"; to: 0.05; duration: 120; easing.type: Easing.InQuad }
        ScriptAction { script: root.gone() }
    }

    // There at once and lit, like a HUD number that just changed, and the light drains off. It leaves by dropping to the
    // HUD's dim level in one step, like a number gone stale, and its place closes over it.
    NumberAnimation { id: hud_enter; target: root; property: "lit"; from: 1; to: 0; duration: 520; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: hud_leave
        PropertyAction { target: root; property: "lit"; value: 0 }
        PropertyAction { target: root; property: "opacity"; value: 0.35 }
        PauseAnimation { duration: 90 }
        NumberAnimation { target: root; property: "folded"; to: 1; duration: 170; easing.type: Easing.InQuad }
        ScriptAction { script: root.gone() }
    }

    // Drifts in from the screen edge, a touch small, and back out the way it came.
    ParallelAnimation {
        id: drift_enter
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: 140; easing.type: Easing.OutQuad }
        NumberAnimation { target: enter_shift; property: "x"; from: 24; to: 0; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation { target: enter_zoom; properties: "xScale,yScale"; from: 0.96; to: 1; duration: 280; easing.type: Easing.OutCubic }
    }
    SequentialAnimation {
        id: drift_leave
        ParallelAnimation {
            NumberAnimation { target: root; property: "opacity"; to: 0; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: enter_shift; property: "x"; to: 24; duration: 170; easing.type: Easing.InCubic }
            NumberAnimation { target: enter_zoom; properties: "xScale,yScale"; to: 0.97; duration: 170; easing.type: Easing.InCubic }
        }
        ScriptAction { script: root.gone() }
    }

    // nvim-notify's slide: the window opens leftward from the screen edge and closes back to it, over text that stands
    // still.
    NumberAnimation { id: cells_enter; target: root; property: "uncovered"; from: 0; to: 1; duration: 200; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: cells_leave
        NumberAnimation { target: root; property: "uncovered"; to: 0; duration: 150; easing.type: Easing.InCubic }
        ScriptAction { script: root.gone() }
    }

    function arrive(wait_ms) {
        arrival_wait.interval = wait_ms;
        root.due = true;
    }

    // The clock starts once the window is up, or the first card's arrival would be over before its first frame.
    Timer {
        id: arrival_wait
        running: root.due && root.on_screen
        onTriggered: {
            root.due = false;
            root.opacity = 1;
            root.motion_anims[root.motion][0].start();
        }
    }

    onLeavingChanged: if (root.leaving) root.leave()
    function leave() {
        // The cursor can no longer leave this card, and a toast that only lost its slot to newer ones must count down
        // when it is shown again.
        if (root.hover_held) root.entry.paused = false;
        root.hover_held = false;
        enter_anim.stop();
        if (root.due || root.opacity === 0) {
            root.due = false;
            // Not from here: the stack is still taking in the change that made this card leave.
            Qt.callLater(root.gone);
            return;
        }
        const [arrival, leaving] = root.motion_anims[root.motion];
        arrival.stop();
        leaving.start();
    }

    // The motion changed or was switched off while the card was moving: it stands where it belongs, in full.
    onMotionChanged: {
        for (const anims of Object.values(root.motion_anims)) anims.forEach(anim => anim.stop());
        // A style without a motion may still be playing its own arrival; `exit_anim` goes on, since it ends in a close.
        for (const arrival of [type_enter, mode7_enter, wobble_enter]) arrival.stop();
        root.typed = 1;
        enter_tilt.angle = 0;
        root.stop_sliding();
        root.opened = 1;
        root.uncovered = 1;
        root.folded = 0;
        root.empty = false;
        root.lit = 0;
        enter_zoom.xScale = enter_zoom.yScale = 1;
        enter_shift.x = 0;
        root.due = false;
        if (root.placed && !enter_anim.running && !exit_anim.running) root.opacity = 1;
    }

    // A dismissed notification is gone from the server at once, while its card still has to draw it leaving.
    RetainableLock {
        object: root.notification
        locked: root.motion !== ""
    }

    // Not bound to in_drawer: a card made in the drawer must stay shown when the frame goes off.
    opacity: 0
    Component.onCompleted: {
        if (root.in_drawer) {
            root.opacity = 1;
            return;
        }
        if (root.motion !== "") return;
        enter_anim.start();
        if (Style.toast_enter === "type") root.typed = 0;
        const arrival = ({ type: type_enter, mode7: mode7_enter, wobble: wobble_enter })[Style.toast_enter];
        if (arrival) arrival.start();
    }

    transform: [
        Rotation {
            id: enter_tilt
            readonly property bool plane: Style.toast_enter === "mode7"
            origin.x: enter_tilt.plane ? root.width / 2 : root.width
            origin.y: enter_tilt.plane ? root.height : 0
            axis { x: enter_tilt.plane ? 1 : 0; y: 0; z: enter_tilt.plane ? 0 : 1 }
        },
        Scale {
            id: enter_zoom
            origin.x: root.motion === "drift" ? root.width : root.width / 2
            origin.y: root.height / 2
        },
        Translate {
            id: enter_shift
        }
    ]

    // Slides in, then types the summary out once.
    SequentialAnimation {
        id: type_enter
        NumberAnimation { target: enter_shift; property: "x"; from: (root.parent ? root.parent.width : 400) + 16; to: 0; duration: 240; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "typed"; from: 0; to: 1; duration: Math.min(1200, root.summary.length * 35) }
    }

    // Flies in once from a small, tilted-back plane to flat.
    ParallelAnimation {
        id: mode7_enter
        NumberAnimation { target: enter_tilt; property: "angle"; from: 70; to: 0; duration: 420; easing.type: Easing.OutCubic }
        NumberAnimation { target: enter_zoom; property: "xScale"; from: 0.25; to: 1; duration: 420; easing.type: Easing.OutCubic }
        NumberAnimation { target: enter_zoom; property: "yScale"; from: 0.25; to: 1; duration: 420; easing.type: Easing.OutCubic }
    }

    // A PS1 affine wobble: slides in tilted and settles through a few overshoots.
    ParallelAnimation {
        id: wobble_enter

        NumberAnimation { target: enter_shift; property: "x"; from: 64; to: 0; duration: 260; easing.type: Easing.OutBack }

        SequentialAnimation {
            NumberAnimation { target: enter_tilt; property: "angle"; from: 7; to: -3; duration: 140; easing.type: Easing.OutQuad }
            NumberAnimation { target: enter_tilt; property: "angle"; to: 1.5; duration: 90 }
            NumberAnimation { target: enter_tilt; property: "angle"; to: 0; duration: 80 }
        }
    }

    Loader {
        active: root.tile && !root.in_drawer
        anchors.fill: parent
        sourceComponent: Modern.CardSurface {
            floating: true
            selected: root.selected
        }
    }

    // A critical one turns its rings red and thickens them.
    Loader {
        active: root.dq
        anchors.fill: parent
        sourceComponent: Nes.DqWindow {
            border.width: root.critical ? 4 : 2
            border.color: root.highlighted ? Style.pal.secondary : root.critical ? Style.pal.error : Style.pal.fg_strong
            ring_color: root.critical ? Style.pal.error : Style.pal.fg_strong
            inner_gap: root.critical ? 2 : 3
        }
    }

    Loader {
        active: root.dialogue
        anchors.fill: parent
        sourceComponent: Snes.SnesWindow {
            lit: root.highlighted
            line_color: root.highlighted ? Style.pal.secondary : root.critical ? Style.pal.error : Style.pal.fg_strong
        }
    }

    Loader {
        active: root.pixel
        anchors.fill: parent
        sourceComponent: PixelBox {
            fill: Style.shade_0
            rings: [root.highlighted ? Style.shade_3 : Style.shade_2, Style.shade_0, Style.shade_3]
        }
    }

    NumberAnimation {
        id: enter_anim
        target: root
        property: "opacity"
        from: 0
        to: 1
        duration: Style.toast_enter === "bloom" ? 420 : 180
        easing.type: Easing.OutCubic
    }

    // The PS2 bloom: a soft light that swells in with the card and fades once.
    Loader {
        active: Style.toast_enter === "bloom" && !root.in_drawer
        anchors.fill: parent
        z: 2
        sourceComponent: Rectangle {
            radius: root.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Style.pal.primary_light, 0.4) }
                GradientStop { position: 0.6; color: Qt.alpha(Style.pal.primary, 0.12) }
                GradientStop { position: 1; color: "transparent" }
            }

            SequentialAnimation on opacity {
                NumberAnimation { from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { to: 0; duration: 650; easing.type: Easing.InOutQuad }
            }
        }
    }

    // Closes with a short fade, then tells the state to actually drop the entry. With a motion the state drops it at once
    // and the card plays its way out after, like every other toast that leaves.
    function close_animated(action) {
        exit_anim.action = action;
        if (root.motion !== "") root.finish_close();
        else exit_anim.start();
    }

    function finish_close() {
        if (!root.entry) return;
        if (exit_anim.action === "dismiss") NotificationState.dismiss(root.entry);
        else if (exit_anim.action === "default") NotificationState.invoke_default(root.entry);
        else NotificationState.hide_toast(root.entry);
    }

    NumberAnimation {
        id: exit_anim
        property string action: "hide"
        target: root
        property: "opacity"
        to: 0
        duration: 150
        easing.type: Easing.InCubic
        onFinished: root.finish_close()
    }

    Loader {
        active: Style.frame_visor && !root.in_drawer
        anchors.fill: parent
        sourceComponent: VisorGlass {
            border_color: root.highlighted ? Style.pal.secondary : Qt.alpha(root.accent, 0.5)
        }
    }

    FrameShade {
        visible: !root.in_drawer && !root.covers_chrome && Style.boxed_cards && Style.frame_shade.a > 0 && !Style.custom_frame
        anchors.fill: parent
        anchors.margins: root.border.width
        top_radius: Math.max(0, root.radius - root.border.width)
        bottom_radius: top_radius
    }

    Loader {
        anchors.fill: parent
        active: Style.frame_watch && !root.own_surface && !root.in_drawer
        sourceComponent: Goldeneye.PopupPanel {
            st: Style
            edge: 4
        }
    }

    CustomFrame {
        visible: !root.in_drawer && !root.covers_chrome
        anchors.fill: parent
        chamfer_edge: root.highlighted ? Style.pal.secondary : root.light_up(root.oasis_critical ? root.accent : Style.frame_border_color)
        octagon_edge: root.highlighted ? Style.pal.secondary : root.light_up(root.accent)
        octagon_cut: Math.min(Style.frame_octagon, 10)
        struts: false
    }

    LockBrackets {
        anchors.margins: 3
        shown: root.selected
    }

    FrameInset {
        visible: !root.in_drawer && !root.covers_chrome && Style.boxed_cards && Style.frame_inset_width > 0 && !root.dq
        edge: root.border.width
        top_radius: root.radius
        bottom_radius: root.radius
    }

    // Keeps a critical Oasis toast marked where its frame cannot: highlighted, the frame turns to the focus color, and in
    // the drawer there is none.
    Rectangle {
        readonly property bool on_oasis_frame: root.oasis_critical && root.highlighted && !root.in_drawer
        visible: on_oasis_frame || root.oasis_critical && root.in_drawer || !Style.boxed_cards && !root.own_surface
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        // Clear of the slanted frame's edge and its cut bottom corner.
        anchors.leftMargin: on_oasis_frame ? 1 : 0
        anchors.bottomMargin: on_oasis_frame ? 10 : 0
        width: 3
        radius: 1.5
        color: root.accent
    }

    Rectangle {
        // Not in the drawer: the rule between cards and the frame's own edge already close each card.
        visible: Style.frame_top_rule && !root.in_drawer && !root.reticle && !root.covers_chrome
        x: root.border.width
        y: root.border.width
        width: root.width - root.border.width * 2
        height: Style.accent_height
        color: root.accent
    }

    DashedOutline {
        visible: root.selected && Style.boxed_cards && Style.selection_outline.a > 0
        anchors.fill: parent
        anchors.margins: 3
        color: Style.selection_outline
    }

    Rectangle {
        visible: root.selected && Style.selection_solid && Style.selection_border.a > 0 && !root.reticle
        anchors.fill: parent
        anchors.margins: 3
        color: "transparent"
        border.width: 1
        border.color: Style.selection_border
    }

    Rectangle {
        visible: Style.card_edge.a > 0 && !(root.selected && Style.selection_bar)
        x: 1
        y: 1
        width: 2
        height: root.height - 2
        color: Style.card_edge
    }

    Rectangle {
        visible: root.selected && Style.selection_bar && !Style.frame_visor
        x: 1
        y: x
        width: 2
        height: root.height - y * 2
        color: Style.caret_color
    }

    Text {
        visible: root.selected && Style.row_cursor !== "" && Style.caret_phase && !root.reticle && !root.dialogue
        x: 3 + Style.inset_pad
        y: layout.y + 1
        text: Style.row_cursor
        color: Style.caret_color
        font.family: Style.font_family
        font.pixelSize: Style.fs(-3)
        font.bold: true
    }

    // Static scanlines; nothing animates them.
    Scanlines {
        visible: Style.scanlines && Style.frame_octagon <= 0
        anchors.fill: parent
        color: Qt.alpha(Style.pal.primary, 0.05)
        period: Style.scanline_period
    }

    Dither {
        visible: !root.in_drawer && !root.covers_chrome && Style.boxed_cards && Style.dither.a > 0
        anchors.fill: parent
        anchors.margins: root.border.width
        color: Style.dither
        radius: root.radius
        top_radius: root.radius
    }

    // Styles with a title strip head the toast like a window: the app line sits on the strip.
    Rectangle {
        visible: Style.title_strip.a > 0 && !root.reticle
        x: root.border.width
        y: root.border.width
        width: root.width - root.border.width * 2
        height: layout.y + header_row.height + 4 - y
        color: Style.title_strip

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: root.light_up(Style.hairline.a > 0 ? Style.hairline : Style.frame_border_color)
        }
    }

    // Under the text, so the text gains contrast from the light instead of losing it.
    Rectangle {
        visible: root.lit > 0
        anchors.fill: parent
        radius: root.radius
        color: Qt.alpha(Style.pal.primary, 0.3 * root.lit)
    }

    Loader {
        id: head
        active: Style.toast_head !== "" && root.app_name !== "" && !root.reticle
        opacity: root.empty ? 0 : 1
        x: -root.cut_left
        y: -root.cut_top
        width: root.full_width
        height: root.implicitHeight
        sourceComponent: ToastHead {
            app_name: root.app_name
            critical: root.critical
            in_drawer: root.in_drawer
        }
    }

    // The popup card's cursor, in place of the row_cursor glyph.
    Loader {
        active: root.dialogue && root.selected
        x: 5
        y: layout.y + 2
        sourceComponent: HandCursor {
            width: 19
            height: 12
        }
    }

    Loader {
        id: reticle_face
        active: root.reticle
        visible: active
        opacity: root.empty ? 0 : 1
        x: -root.cut_left
        y: -root.cut_top
        width: root.full_width
        sourceComponent: Reticle.ReticleToast {
            app_name: root.notification ? root.notification.appName : ""
            summary: root.summary
            body: root.notification ? NotificationState.clean_body(root.notification.body) : ""
            level: root.notification && root.notification.urgency === NotificationUrgency.Critical ? "critical" : root.notification && root.notification.urgency === NotificationUrgency.Low ? "low" : "normal"
            actions: root.actions
            relative_time: root.relative_time
            selected: root.selected
            hovered: root.highlighted && !root.selected
            focused_action: root.focused_action
            in_drawer: root.in_drawer
            onOpen: root.open_button()
            onDismiss: root.close_animated("dismiss")
            onAction: index => NotificationState.invoke_action(root.entry, root.actions[index])
        }
    }

    RowLayout {
        id: layout
        visible: !root.reticle
        opacity: root.empty ? 0 : 1
        readonly property real left_pad: (root.tile ? 14 : Style.row_cursor !== "" ? 16 : 12) + Style.inset_pad + (root.dialogue ? 14 : 0)
        readonly property real right_pad: (root.tile ? 14 : 8) + Style.inset_pad + Style.slant_room + (root.dialogue ? 8 : 0)
        x: layout.left_pad - root.cut_left
        y: (root.tile ? 14 : 8) + Style.inset_pad + root.head_room - root.cut_top
        width: root.full_width - layout.left_pad - layout.right_pad
        spacing: root.tile ? 12 : 8

        Loader {
            active: Style.console_views === "ps1"
            visible: active
            Layout.alignment: Qt.AlignTop
            sourceComponent: Ps1.CodecPortrait {
                notification: root.notification
                size: 38
            }
        }

        Loader {
            active: root.tile
            visible: active
            Layout.alignment: Qt.AlignTop
            sourceComponent: Modern.AccentTile {
                tint: root.notification && root.notification.urgency === NotificationUrgency.Critical ? Style.pal.label : Style.pal.info
                glyph: "\u{f0f3}"
                notification: root.notification
            }
        }

        Image {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            visible: Style.console_views !== "ps1" && !root.tile && root.notification && (root.notification.image !== "" || root.notification.appIcon !== "")
            source: root.notification ? (root.notification.image !== "" ? root.notification.image : Quickshell.iconPath(root.notification.appIcon, true)) : ""
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            fillMode: Image.PreserveAspectFit
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2

            RowLayout {
                id: header_row
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.bottomMargin: Style.title_strip.a > 0 ? 6 : 0
                spacing: 6

                Loader {
                    active: root.notify
                    visible: active
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    sourceComponent: Neovim.NotifyHeader {
                        app: root.notification ? root.notification.appName : ""
                        age: root.relative_time
                        level: root.urgency_tag === "" ? "" : root.notification.urgency === NotificationUrgency.Critical ? "critical" : "low"
                        accent: root.accent
                    }
                }

                Text {
                    visible: !root.notify
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    // The NES font is wide enough to lose the urgency tag off the end, so it gives up the app name instead.
                    elide: root.dq && root.urgency_tag !== "" ? Text.ElideMiddle : Text.ElideRight
                    // The speech box names its speaker and puts age and urgency apart; a head already has the name.
                    text: root.dialogue ? (root.app_name === "" ? "" : root.app_name + ":")
                        : Style.toast_head !== "" ? root.relative_time + root.urgency_tag
                        : Style.boxed_cards
                        ? "[" + (root.notification ? root.notification.appName : "") + "] " + root.relative_time + root.urgency_tag
                        : (root.notification ? root.notification.appName : "") + "  ·  " + root.relative_time
                    color: root.light_up(root.dialogue ? (root.critical ? Style.pal.label : Style.pal.secondary) : Style.boxed_cards ? root.accent : Style.text_muted)
                    font.family: Style.font_family
                    font.pixelSize: Style.font_size - (Style.boxed_cards ? 3 : 4)
                    style: root.text_style
                    styleColor: root.glow_color
                }

                Text {
                    visible: root.dialogue
                    text: root.relative_time + root.urgency_tag
                    // Muted text is lost on the speech box. The pale red keeps a critical one marked while hover or selection
                    // has the border.
                    color: root.critical ? Qt.tint(Style.pal.fg_strong, Qt.alpha(Style.pal.error, 0.5)) : Style.pal.fg
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(-5)
                }

                Text {
                    text: "×"
                    color: root.light_up(Style.text_dim)
                    font.family: Style.font_family
                    font.pixelSize: Style.fs(2)

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        onClicked: root.close_animated("dismiss")
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                Layout.leftMargin: root.speech_indent
                // Text defaults to AutoText, which would render a summary like "<img ...>" as rich text.
                textFormat: Text.PlainText
                text: root.typed < 1 ? root.summary.slice(0, Math.ceil(root.typed * root.summary.length)) : root.summary
                color: Style.pal.fg
                font.bold: Style.title_font_family === Style.font_family
                font.family: Style.title_font_family
                font.pixelSize: Style.font_size + (Style.boxed_cards ? 0 : 1)
                style: root.text_style
                styleColor: root.glow_color
            }

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.leftMargin: root.speech_indent
                visible: root.notification && NotificationState.clean_body(root.notification.body) !== ""
                maximumLineCount: 4
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                // StyledText (unlike RichText) elides correctly; clean_body leaves it only b, i, u, a and br.
                textFormat: Text.StyledText
                text: root.notification ? NotificationState.clean_body(root.notification.body) : ""
                // Muted text is lost on the speech box under a light palette.
                color: root.light_up(root.dialogue ? Style.pal.fg : Style.text_muted)
                // The NES pixel font's own line height leaves wrapped lines touching.
                lineHeight: root.in_drawer && root.dq ? 1.3 : 1
                lineHeightMode: Text.ProportionalHeight
                font.family: Style.font_family
                font.pixelSize: Style.font_size
            }

            Flow {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.topMargin: 2
                visible: root.actions.length > 0
                spacing: 6

                Repeater {
                    model: root.actions

                    Rectangle {
                        id: action_chip
                        required property var modelData
                        required property int index
                        readonly property bool focused: action_chip.index === root.focused_action
                        readonly property bool hand: action_chip.focused && Style.hand_cursor

                        implicitWidth: Math.min(action_label.implicitWidth + 16 + (action_chip.hand ? 20 : 0), layout.width)
                        implicitHeight: 22
                        radius: Style.pill_chips ? height / 2 : Style.radius(11)
                        // A selected Modern or Neovim card is light enough to swallow their unfocused fill.
                        color: action_chip.hand ? "transparent" : action_chip.focused ? Style.chip_pick : root.selected && (root.tile || root.notify) ? Style.pal.bg_crust : Style.boxed_cards ? "transparent" : root.tile ? Style.tab_active_bg : Style.pal.bg_surface
                        border.width: Style.boxed_cards || action_chip.focused ? 1 : 0
                        border.color: action_chip.focused ? Style.chip_pick : Style.chip_border.a > 0 ? Style.chip_border : Style.key_border

                        Text {
                            id: action_label
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: action_chip.hand ? 10 : 0
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, layout.width - 16)
                            horizontalAlignment: Text.AlignHCenter
                            text: action_chip.modelData.text
                            color: action_chip.hand ? Style.pal.fg_strong : action_chip.focused ? Style.pal.bg_crust : Style.chip_fg.a > 0 ? Style.chip_fg : Style.pal.secondary
                            font.bold: action_chip.focused
                            font.family: Style.font_family
                            font.pixelSize: Style.font_size - (Style.boxed_cards ? 3 : 4)
                            style: action_chip.focused ? Text.Normal : root.text_style
                            styleColor: root.glow_color
                        }

                        HandCursor {
                            visible: action_chip.hand
                            anchors.right: action_label.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 10
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                NotificationState.invoke_action(root.entry, action_chip.modelData);
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        visible: root.highlighted && (root.tile || root.oasis) && !Style.frame_visor && !Style.custom_frame && !root.in_drawer
        anchors.fill: parent
        z: 3
        radius: root.radius
        color: "transparent"
        border.width: 2
        border.color: Style.pal.secondary
    }

    // Cards with no face of their own share the drawer's material, so a rule between them stands in for each one's border;
    // a hovered card gets its outline back.
    Rectangle {
        visible: root.in_drawer && !root.reticle && !root.drawer_face
        anchors.fill: parent
        z: 3
        color: "transparent"
        border.width: root.highlighted ? 1 : 0
        border.color: Style.pal.secondary
    }

    Rectangle {
        visible: root.in_drawer && !root.drawer_face && (!root.highlighted || root.reticle)
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Style.hairline.a > 0 ? Style.hairline : Qt.alpha(Style.frame_border_color, 0.5)
    }

    HoverHandler {
        id: hover_handler
        onHoveredChanged: root.reconcile_hover()
    }

    onMovingChanged: root.reconcile_hover()

    // Pauses or resumes the countdown to match the cursor, but only once the stack has settled: cards slide under a
    // still cursor while it moves, and each false enter or leave would restart the full interval.
    function reconcile_hover() {
        if (!root.entry || root.leaving) return;
        const action = ToastExtent.hover_action(root.moving, hover_handler.hovered, root.hover_held);
        if (action === "pause") NotificationState.pause_toast(root.entry);
        else if (action === "resume") NotificationState.resume_toast(root.entry);
        else return;
        root.hover_held = action === "pause";
    }

    // The Open button does what Enter does on a focused stack: it lets go of the keyboard, then opens the default action
    // or, with none, just hides the toast. A background click keeps its own policy in open_default.
    function open_button() {
        NotificationState.leave_toast_focus();
        root.close_animated("default");
    }

    function open_default() {
        const has_default = NotificationState.find_default_action(root.notification) !== null;
        root.close_animated(has_default ? "default" : "hide");
    }

    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: root.open_default()
    }
}
