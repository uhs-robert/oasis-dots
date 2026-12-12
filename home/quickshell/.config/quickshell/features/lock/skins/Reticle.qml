pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import "ui/Menu.js" as Menu

// The Reticle look on the lock and the login screen: a bracketed card on plain dark, the time, a row of masked password cells
// and a key row. It takes no focus and no text input; the host types the password and this skin only reads the ctx.
// The colours come from Theme, not Style, so the card looks the same under any style.
Item {
    id: root

    property var ctx: null
    readonly property int unlock_ms: 400

    readonly property string mode_indicator: "own"
    readonly property string mode_font: root.mono
    readonly property color mode_color: root.accent

    readonly property string sans: "Jura"
    readonly property string mono: "Share Tech Mono"
    readonly property color ink: Theme.fg_strong
    readonly property color ink_40: Qt.alpha(Theme.fg_strong, 0.40)
    readonly property color ink_22: Qt.alpha(Theme.fg_strong, 0.22)
    readonly property color accent: Theme.theme_primary_light
    readonly property color alert: Theme.bright_red
    readonly property color card_bg: Qt.tint(Theme.bg_crust, Qt.alpha(Theme.bg_surface, 0.28))

    // One unit is a board pixel: the board draws the card 600 x 480 on a 940 x 600 screen.
    readonly property real u: Math.max(0.2, Math.min(root.height / 600, root.width / 700))
    readonly property int cell_count: 12

    readonly property bool animate: !!root.ctx && root.ctx.animate === true
    readonly property var motion: root.ctx && root.ctx.motion ? root.ctx.motion : null
    readonly property string phase: root.ctx && root.ctx.phase ? root.ctx.phase : "idle"
    readonly property bool login: !!root.ctx && root.ctx.login === true
    readonly property bool insert: !!root.ctx && root.ctx.insert === true
    readonly property bool checking: !!root.ctx && root.ctx.checking === true
    readonly property int typed: root.ctx && root.ctx.buffer_length ? root.ctx.buffer_length : 0
    readonly property bool saver: root.phase === "saver"
    readonly property bool wrong: root.phase === "wrong" || root.flash
    // On the login screen the greeter takes F11 and F12 in every mode, so the caps stay lit there.
    readonly property bool power_ok: root.login || (!root.insert && root.typed === 0)

    readonly property string scene: root.ctx && root.ctx.scene !== undefined ? String(root.ctx.scene) : ""
    readonly property string power_item: Menu.item_of(root.scene, "reticle:", "")
    readonly property string power_note: Menu.note_of(root.scene, "reticle:")

    // Reached only on an animated ctx: bracket lock-in once, red flash after a rejection, collapse on unlock.
    property real lockin: 1
    property real collapse: 0
    property bool flash: false

    readonly property bool caret_on: !root.animate || !root.motion || Math.floor(root.motion.t * 2) % 2 === 0

    readonly property string state_text: {
        // A power request that did not take effect leaves "running" set, so password feedback outranks it.
        if (root.checking) return "CHECKING";
        if (root.wrong) return "WRONG";
        if (root.power_note === "running") return root.power_item === "reboot" ? "REBOOTING" : "POWERING OFF";
        if (root.power_note === "armed") return "CONFIRM " + (root.power_item === "reboot" ? "F11" : "F12") + " AGAIN";
        if (root.power_note === "preview") return "PREVIEW ONLY";
        return "READY";
    }
    readonly property bool state_alert: root.wrong || root.power_note === "armed"
    readonly property color state_color: root.state_alert ? root.alert : root.checking ? root.ink : root.accent
    readonly property string label_text: {
        const c = root.ctx;
        if (!c) return "PASSWORD";
        // The chip already says WRONG for the plain rejection. A lockout, a PAM text or the greeter's power confirmation needs the label.
        // The message comes first so a verification prompt cannot push it out.
        const parts = [];
        if (c.message && c.message !== "Wrong password") parts.push(String(c.message).split("\n")[0]);
        if (c.prompt) parts.push(String(c.prompt));
        return parts.length > 0 ? parts.join("  /  ").toUpperCase() : "PASSWORD";
    }

    function claim_sound() {
        const c = root.ctx;
        if (c && c.sound === true && !c.sound_owner) c.sound_owner = root;
    }

    // An armed power key is a pending confirm, so anything but the second press drops it.
    function disarm() {
        if (root.power_note !== "armed" || !root.ctx) return;
        root.ctx.scene = Menu.note_cleared(root.scene, ["reticle:"]);
    }

    onTypedChanged: if (root.typed > 0) root.disarm()

    function handle_key(event) {
        const c = root.ctx;
        // The greeter owns F11 and F12 on the login screen in every mode, with its own confirmation, so two states cannot disagree.
        if (root.login || Menu.blocked(c)) return false;
        if (event.key === Qt.Key_Escape) {
            if (root.power_note !== "armed" && root.power_note !== "preview") return false;
            c.scene = Menu.note_cleared(root.scene, ["reticle:"]);
            return true;
        }
        if (Menu.ctrl(event) || root.insert) return false;
        const item = event.key === Qt.Key_F11 ? "reboot" : event.key === Qt.Key_F12 ? "poweroff" : "";
        if (item === "") return false;
        // A held key repeats: only a fresh press may arm or confirm.
        if (event.isAutoRepeat) return true;
        const note = root.power_item === item ? root.power_note : "";
        Menu.power_step(c, "reticle:", item, note);
        return true;
    }

    Component.onCompleted: {
        if (!root.animate || root.phase !== "idle") return;
        root.lockin = 0;
        lockin_in.start();
    }

    onPhaseChanged: {
        if (root.saver) root.disarm();
        if (root.phase === "unlock") {
            if (root.animate) collapse_out.start();
            return;
        }
        collapse_out.stop();
        root.collapse = 0;
    }

    Connections {
        target: root.ctx
        function onRejected() {
            root.disarm();
            if (!root.animate) return;
            root.flash = true;
            flash_end.restart();
            root.claim_sound();
            if (root.ctx.sound_owner === root) root.ctx.cue("error");
        }
    }

    Component.onDestruction: {
        if (root.ctx && root.ctx.sound_owner === root) root.ctx.sound_owner = null;
    }

    NumberAnimation {
        id: lockin_in
        target: root
        property: "lockin"
        to: 1
        duration: 250
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: collapse_out
        target: root
        property: "collapse"
        from: 0
        to: 1
        duration: root.unlock_ms
        easing.type: Easing.InOutQuad
    }

    // Runs only while a power key is armed, so an idle lock has no running timer.
    Timer {
        id: arm_expiry
        interval: 4000
        running: root.power_note === "armed"
        onTriggered: root.disarm()
    }

    onPower_itemChanged: if (arm_expiry.running) arm_expiry.restart()

    Timer {
        id: flash_end
        interval: 300
        onTriggered: root.flash = false
    }

    // Eight 1px strokes at the corners of the parent, pushed out by `grow` while the brackets lock in.
    component Brackets: Item {
        id: br

        property real arm: 12
        property color tone: root.ink
        property real grow: 0

        anchors.fill: parent
        anchors.margins: -br.grow

        Repeater {
            model: 8
            Rectangle {
                id: stroke
                required property int index
                readonly property bool at_right: stroke.index % 4 >= 2
                readonly property bool at_bottom: stroke.index % 2 === 1
                readonly property bool is_horizontal: stroke.index < 4
                width: stroke.is_horizontal ? br.arm : 1
                height: stroke.is_horizontal ? 1 : br.arm
                x: stroke.at_right ? br.width - stroke.width : 0
                y: stroke.at_bottom ? br.height - stroke.height : 0
                color: br.tone
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg_crust
    }

    // The faint frame around the screen.
    Item {
        id: frame
        x: 16 * root.u
        y: 16 * root.u
        width: root.width - 32 * root.u
        height: root.height - 32 * root.u
        opacity: Math.max(0, 1 - Math.max(0, root.collapse - 0.7) / 0.3) * (root.saver ? 0.5 : 1)

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: root.ink_22
        }

        Brackets {
            arm: 22 * root.u
            tone: root.ink_40
            grow: (1 - root.lockin) * 10 * root.u
            opacity: root.lockin
        }
    }

    Item {
        id: card
        readonly property real full_h: 480 * root.u
        readonly property real strip_h: 42 * root.u
        width: 600 * root.u
        height: card.strip_h + (card.full_h - card.strip_h) * (1 - root.collapse)
        x: (root.width - card.width) / 2
        y: (root.height - card.full_h) / 2
        opacity: root.saver ? 0.5 : 1

        Rectangle {
            anchors.fill: parent
            color: root.card_bg
            border.width: 1
            border.color: root.ink_22
        }

        Brackets {
            grow: (1 - root.lockin) * 8 * root.u
            opacity: root.lockin
        }

        // Title strip.
        Item {
            id: strip
            width: card.width
            height: card.strip_h

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 20 * root.u
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                font.family: root.sans
                font.pixelSize: 13 * root.u
                font.letterSpacing: 13 * root.u * 0.14
                color: root.ink
                text: (root.login ? "LOGIN" : "LOCKED")
                leftPadding: slashes.implicitWidth + 4 * root.u

                Text {
                    id: slashes
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    font: parent.font
                    color: root.ink_40
                    text: "/// "
                }
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 20 * root.u
                anchors.verticalCenter: parent.verticalCenter
                width: card.width / 2
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                textFormat: Text.PlainText
                font.family: root.mono
                font.pixelSize: 12 * root.u
                color: root.ink_40
                text: root.ctx ? (root.ctx.user || "") + (root.ctx.host ? "@" + root.ctx.host : "") : ""
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.ink_22
            }
        }

        // Everything under the strip fades before the card closes onto it.
        Item {
            id: body
            y: card.strip_h
            width: card.width
            height: card.full_h - card.strip_h
            opacity: Math.max(0, 1 - root.collapse * 2.5)

            Text {
                id: clock
                y: 30 * root.u
                x: 20 * root.u
                width: parent.width - 40 * root.u
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                font.family: root.mono
                font.pixelSize: 112 * root.u
                // The ctx time may carry am or pm, which the board's 24-hour clock does not.
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 40 * root.u
                font.letterSpacing: 112 * root.u * 0.02
                lineHeight: 112 * root.u
                lineHeightMode: Text.FixedHeight
                color: root.ink
                text: root.ctx && root.ctx.time_text ? root.ctx.time_text : ""
            }

            Text {
                id: date
                y: clock.y + clock.height + 12 * root.u
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                font.family: root.sans
                font.pixelSize: 15 * root.u
                font.letterSpacing: 15 * root.u * 0.2
                color: root.ink_40
                text: root.ctx && root.ctx.date_text ? String(root.ctx.date_text).toUpperCase() : ""
            }

            Row {
                id: cells
                y: date.y + date.height + 34 * root.u
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 5 * root.u

                Repeater {
                    model: root.cell_count

                    Rectangle {
                        id: cell
                        required property int index
                        readonly property bool filled: cell.index < root.typed
                        readonly property bool at_caret: cell.index === root.typed
                        readonly property color tone: root.wrong ? root.alert : root.accent
                        width: 26 * root.u
                        height: 34 * root.u
                        color: "transparent"
                        border.width: 1
                        border.color: cell.filled || cell.at_caret ? cell.tone : root.ink_22

                        Rectangle {
                            anchors.centerIn: parent
                            width: 8 * root.u
                            height: 8 * root.u
                            visible: cell.filled
                            color: cell.tone
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: 2
                            height: 18 * root.u
                            visible: cell.at_caret && root.caret_on && !root.wrong
                            color: root.accent
                        }
                    }
                }
            }

            Item {
                id: status_row
                y: cells.y + cells.height + 20 * root.u
                x: 40 * root.u
                width: parent.width - 80 * root.u
                height: 22 * root.u

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - chips.width - 12 * root.u
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: root.mono
                    font.pixelSize: 11 * root.u
                    font.letterSpacing: 11 * root.u * 0.1
                    color: root.ink_40
                    text: root.label_text
                }

                Row {
                    id: chips
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8 * root.u

                    Chip {
                        visible: !!root.ctx && root.ctx.caps_lock === true
                        label: "CAPS LOCK"
                        tone: root.alert
                    }

                    Chip {
                        label: root.state_text
                        tone: root.state_color
                        dot: true
                    }
                }
            }

            // The key row: ENTER, and the power keys when nothing is typed.
            Item {
                id: key_row
                y: body.height - 52 * root.u
                width: parent.width
                height: 52 * root.u

                Rectangle {
                    width: parent.width
                    height: 1
                    color: root.ink_22
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 10 * root.u

                    KeyCap { key: "ENTER"; label: root.login ? "LOG IN" : "UNLOCK" }
                    KeyCap { key: "F11"; label: "REBOOT"; active: root.power_ok; armed: root.power_item === "reboot" && root.power_note === "armed" }
                    KeyCap { key: "F12"; label: "POWER OFF"; active: root.power_ok; armed: root.power_item === "poweroff" && root.power_note === "armed" }
                }
            }
        }
    }

    // Bottom-left, because this skin draws its own mode indicator inside the frame.
    Text {
        x: 32 * root.u
        y: root.height - 32 * root.u - height
        visible: root.insert
        textFormat: Text.PlainText
        font.family: root.mono
        font.pixelSize: 12 * root.u
        font.letterSpacing: 12 * root.u * 0.1
        color: root.accent
        text: "-- INSERT --"
        opacity: frame.opacity
    }

    component Chip: Rectangle {
        id: chip
        property string label: ""
        property color tone: root.accent
        property bool dot: false

        width: chip_row.width + 18 * root.u
        height: 22 * root.u
        color: "transparent"
        border.width: 1
        border.color: chip.tone

        Row {
            id: chip_row
            anchors.centerIn: parent
            spacing: 6 * root.u

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.dot
                width: 5 * root.u
                height: 5 * root.u
                color: chip.tone
            }

            Text {
                textFormat: Text.PlainText
                font.family: root.mono
                font.pixelSize: 11 * root.u
                font.letterSpacing: 11 * root.u * 0.1
                color: chip.tone
                text: chip.label
            }
        }
    }

    component KeyCap: Rectangle {
        id: cap
        property string key: ""
        property string label: ""
        property bool active: true
        property bool armed: false

        width: cap_row.width + 18 * root.u
        height: 24 * root.u
        color: "transparent"
        border.width: 1
        border.color: cap.armed ? root.alert : root.ink_22
        opacity: cap.active ? 1 : 0.4

        Row {
            id: cap_row
            anchors.centerIn: parent
            spacing: 8 * root.u

            Text {
                textFormat: Text.PlainText
                font.family: root.mono
                font.pixelSize: 11 * root.u
                font.letterSpacing: 11 * root.u * 0.1
                color: cap.armed ? root.alert : root.ink
                text: cap.key
            }

            Text {
                textFormat: Text.PlainText
                font.family: root.mono
                font.pixelSize: 11 * root.u
                font.letterSpacing: 11 * root.u * 0.1
                color: cap.armed ? root.alert : root.ink_40
                text: cap.label
            }
        }
    }
}
