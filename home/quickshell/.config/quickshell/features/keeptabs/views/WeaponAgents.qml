pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.theme
import qs.ui
import qs.features.clock
import qs.features.popups
import qs.features.popups.frames
import qs.styles.halflife.widgets
import "KeeptabsFormat.js" as Fmt
import "WeaponFormat.js" as Hev

// The Agents tab as the HL1 weapon-selection menu: a numbered slot per state, the open slot's sessions as full-width
// bars, and a HUD line for the selected session with its context as ammunition. Contract as in AgentsView.
Item {
    id: root

    property var sessions: []
    property int selected: 0
    property int pick_exit: 0
    property var st: Style
    property var on_select: function (i) {}
    property var on_activate: function (id) {}
    property bool draws_footer: true
    readonly property real wanted_width: 520
    readonly property real wanted_height: root.plan.height
    readonly property bool moves_across: true

    readonly property var colors: ({ error: Style.pal.error, ok: Style.pal.ok, warning: Style.pal.warning, text_primary: root.st.text_primary, text_dim: root.st.text_dim })
    readonly property color hl: Style.text_primary
    readonly property color hl_t: Style.text_muted
    // Other styles leave these tokens transparent, so a borrowed layout falls back to the palette.
    readonly property color hairline: Style.hairline.a > 0 ? Style.hairline : Qt.alpha(Style.pal.fg_strong, 0.55)
    readonly property color hairline_dim: Style.hairline_dim.a > 0 ? Style.hairline_dim : Qt.alpha(Style.pal.fg_strong, 0.24)
    readonly property color selection_bg: Style.selection_bg.a > 0 ? Style.selection_bg : Qt.alpha(Style.pal.primary, 0.18)

    readonly property real title_line: Math.ceil(title_metrics.height)
    readonly property real sub_line: Math.ceil(sub_metrics.height)
    readonly property var sizes: ({
        gap: 6,
        slots: 30,
        row: root.title_line + root.sub_line + 11,
        selected_row: 2 * root.title_line + 2 * root.sub_line + 12,
        row_gap: 3,
        more: Style.px(13),
        warning: Style.px(21),
        hud: Style.px(82),
        footer: footer.implicitHeight,
        empty: Style.px(90)
    })
    // The first row shown when the open slot holds more than fit.
    property int first_row: 0
    readonly property var plan: Hev.agents_layout(root.sessions, root.selected, root.first_row, root.sizes)
    readonly property var all_slots: Hev.slots(root.sessions)
    readonly property var current: root.sessions[root.selected] || null

    onSelectedChanged: root.ensure_visible(root.selected)
    onSessionsChanged: root.ensure_visible(root.selected)

    function nav_target(i, dx, dy) {
        return Hev.nav_target(root.sessions, i, dx, dy);
    }

    function ensure_visible(i) {
        const session = root.sessions[i];
        if (!session) return;
        const items = Hev.slots(root.sessions)[Hev.slot_of(session)].items;
        root.first_row = Hev.window_top(root.first_row, items.findIndex(item => item.index === i), items.length);
    }

    // Reading the clock makes a binding run again each minute; the time itself is exact, as `date` may lag.
    function now_ms() {
        return Math.max(clock.date.getTime(), Date.now());
    }

    function context_color(session) {
        return Hev.has_context(session) ? Fmt.context_bar_color(session.context_pct, root.colors) : root.hl_t;
    }

    SystemClock {
        id: clock
        enabled: Popups.open_name === "keeptabs"
        precision: SystemClock.Minutes
    }

    WheelStepper {
        id: wheel_stepper
    }

    FontMetrics {
        id: title_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-1)
        font.bold: true
    }

    FontMetrics {
        id: sub_metrics
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-4)
    }

    component Caps: Text {
        color: root.hl_t
        font.family: root.st.font_family
        font.pixelSize: root.st.fs(-6)
        font.bold: true
        font.letterSpacing: 2
    }

    component Readout: Text {
        color: root.hl
        font.family: Style.number_font
        font.bold: true
    }

    component MoreLine: Item {
        id: more
        property string text: ""

        width: parent.width
        height: root.sizes.more

        Caps {
            id: more_text
            x: 2
            anchors.verticalCenter: parent.verticalCenter
            text: more.text
        }

        Rectangle {
            visible: more.text !== ""
            x: more_text.width + 8
            width: parent.width - x
            height: 1
            anchors.verticalCenter: parent.verticalCenter
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: root.hairline_dim }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }

    Column {
        width: parent.width
        spacing: root.sizes.gap

        // The four slots; the open one is filled and reaches down to the list.
        Row {
            id: slot_row
            width: parent.width
            height: root.sizes.slots
            spacing: 4

            Repeater {
                model: root.all_slots

                Item {
                    id: slot
                    required property var modelData
                    required property int index
                    readonly property var items: slot.modelData.items
                    readonly property bool open: root.sessions.length > 0 && slot.index === root.plan.open
                    readonly property color ink: slot.open ? Theme.bg_crust : root.hl

                    width: (slot_row.width - 3 * slot_row.spacing) / 4
                    height: parent.height
                    opacity: slot.items.length === 0 ? 0.45 : 1

                    Rectangle {
                        width: parent.width
                        height: slot.open ? parent.height : 18
                        color: slot.open ? root.hl : "transparent"
                        border.width: slot.open ? 0 : 1
                        border.color: root.hairline_dim
                    }

                    Readout {
                        id: slot_number
                        width: 17
                        height: 18
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: String(slot.index + 1)
                        color: slot.ink
                        font.pixelSize: 12
                    }

                    Rectangle {
                        x: slot_number.width
                        width: 1
                        height: 18
                        color: slot.open ? Qt.alpha(Theme.bg_crust, 0.4) : root.hairline_dim
                    }

                    Caps {
                        x: slot_number.width + 5
                        width: slot_count.x - x - 3
                        height: 18
                        verticalAlignment: Text.AlignVCenter
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 6
                        text: slot.modelData.name.toUpperCase()
                        color: slot.open ? Theme.bg_crust : root.hl_t
                        font.letterSpacing: 0.8
                    }

                    Readout {
                        id: slot_count
                        x: parent.width - width - 5
                        height: 18
                        verticalAlignment: Text.AlignVCenter
                        text: String(slot.items.length)
                        color: slot.ink
                        font.pixelSize: 13
                    }

                    // One pip per session in a closed slot, coloured by how full its context is.
                    Row {
                        id: pips
                        visible: !slot.open
                        x: 1
                        y: 22
                        spacing: slot.items.length > 14 ? 1 : 2
                        readonly property real pip_width: Math.max(1, Math.min(9, (slot.width - 6 - pips.spacing * (slot.items.length - 1)) / Math.max(1, slot.items.length)))

                        Repeater {
                            model: pips.visible ? slot.items : []

                            Rectangle {
                                required property var modelData
                                width: pips.pip_width
                                height: 5
                                antialiasing: true
                                color: Hev.has_context(modelData.session) ? root.context_color(modelData.session) : root.hairline_dim
                                transform: Matrix4x4 {
                                    matrix: Qt.matrix4x4(1, -0.53, 0, 2.65, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: slot.items.length > 0 && !slot.open
                        onClicked: root.on_select(slot.items[0].index)
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: root.plan.list_height

            Text {
                anchors.centerIn: parent
                visible: root.sessions.length === 0
                text: root.pick_exit === 0 ? "No agent sessions" : root.pick_exit === 127 ? "keeptabs-pick not available" : "keeptabs-pick failed"
                color: root.st.text_dim
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-2)
            }

            // Scrolls the rows without moving the cursor.
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const notches = wheel_stepper.consume_event(event);
                    if (notches === 0) return;
                    const count = root.all_slots[root.plan.open].items.length;
                    root.first_row = Hev.window_top(root.first_row - notches, -1, count);
                }
            }

            Column {
                width: parent.width
                visible: root.sessions.length > 0
                spacing: root.sizes.row_gap

                MoreLine {
                    visible: root.plan.scrolls
                    text: root.plan.above > 0 ? "▲ " + root.plan.above + " MORE" : ""
                }

                Repeater {
                    model: root.plan.rows

                    Rectangle {
                        id: bar
                        required property var modelData
                        readonly property var session: bar.modelData.session
                        readonly property bool current: bar.modelData.index === root.selected
                        readonly property bool has_context: Hev.has_context(bar.session)
                        readonly property real ammo_width: Math.min(172, Math.round(bar.width * 0.3))

                        width: parent.width
                        height: bar.current ? names.implicitHeight + 11 : root.sizes.row
                        color: bar.current ? root.selection_bg : "transparent"
                        border.width: 1
                        border.color: bar.current ? root.hairline : root.hairline_dim

                        // The state lamp.
                        Rectangle {
                            x: 3
                            y: 3
                            width: 3
                            height: parent.height - 6
                            color: Fmt.state_color(bar.session.state, root.colors)
                        }

                        Column {
                            id: names
                            x: 14
                            y: 5
                            width: bar.width - x - bar.ammo_width - 18
                            spacing: 1

                            Text {
                                width: parent.width
                                wrapMode: bar.current ? Text.Wrap : Text.NoWrap
                                maximumLineCount: bar.current ? 2 : 1
                                elide: Text.ElideRight
                                lineHeightMode: Text.FixedHeight
                                lineHeight: root.title_line
                                text: bar.session.title || "Untitled"
                                textFormat: Text.PlainText
                                color: bar.current ? Style.pal.fg_strong : root.hl
                                font.family: title_metrics.font.family
                                font.pixelSize: title_metrics.font.pixelSize
                                font.weight: bar.current ? Font.Bold : Font.DemiBold
                            }

                            // The selected bar shows this line in full, over two lines if it must.
                            Text {
                                width: parent.width
                                wrapMode: bar.current ? Text.Wrap : Text.NoWrap
                                maximumLineCount: bar.current ? 2 : 1
                                elide: Text.ElideRight
                                lineHeightMode: Text.FixedHeight
                                lineHeight: root.sub_line
                                text: [bar.session.agent || "claude", bar.session.project, bar.session.where].filter(part => part).join(" · ")
                                textFormat: Text.PlainText
                                color: root.hl_t
                                font: sub_metrics.font
                            }
                        }

                        Item {
                            x: bar.width - bar.ammo_width - 9
                            y: 5
                            width: bar.ammo_width
                            height: root.title_line + root.sub_line + 1

                            SkewBar {
                                visible: bar.has_context
                                y: Math.round((root.title_line - height) / 2)
                                width: parent.width - 48
                                height: 9
                                value: bar.has_context ? bar.session.context_pct / 100 : 0
                                on_color: root.context_color(bar.session)
                            }

                            Readout {
                                anchors.right: parent.right
                                height: root.title_line
                                verticalAlignment: Text.AlignVCenter
                                text: bar.has_context ? bar.session.context_pct + "%" : "--"
                                color: root.context_color(bar.session)
                                font.pixelSize: root.st.fs(-2)
                            }

                            Readout {
                                anchors.right: parent.right
                                y: root.title_line + 1
                                height: root.sub_line
                                verticalAlignment: Text.AlignVCenter
                                text: root.now_ms() && Fmt.age(bar.session.since)
                                color: root.hl_t
                                font.pixelSize: root.st.fs(-5)
                                font.bold: false
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.on_select(bar.modelData.index);
                                root.on_activate(bar.session.id);
                            }
                        }
                    }
                }
            }

            // Pinned to the list's foot, so it holds still while the selected bar's height changes above it.
            MoreLine {
                visible: root.plan.scrolls
                anchors.bottom: parent.bottom
                text: root.plan.below > 0 ? "▼ " + root.plan.below + " MORE" : ""
            }
        }

        Item {
            width: parent.width
            height: root.sizes.warning
            visible: root.plan.warning_room

            WeaponWarning {
                anchors.fill: parent
                visible: root.plan.warning
                st: root.st
                text: "WARNING: CONTEXT RESERVES CRITICAL"
            }
        }

        // The HUD line for the selected session.
        Item {
            id: hud
            visible: root.current !== null
            width: parent.width
            height: root.sizes.hud

            readonly property bool has_context: Hev.has_context(root.current)
            readonly property color tone: root.context_color(root.current)
            readonly property var held: root.current ? Hev.duration(root.now_ms() / 1000 - root.current.since) : ({ value: "", unit: "" })
            // The context cell is a quarter wider than the other two.
            readonly property real unit_width: (hud.width - 2 * 29) / 3.25

            Rectangle {
                width: parent.width
                height: 1
                color: root.hairline
            }

            Item {
                y: 10
                width: hud.unit_width * 1.25
                height: parent.height - y

                Shape {
                    width: 24
                    height: 28
                    y: 2
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: -1
                        fillColor: hud.tone
                        PathSvg { path: "M7.5 26.5V11.5C7.5 6.5 9.6 3.2 12 1.5c2.4 1.7 4.5 5 4.5 10v15z" }
                    }
                }

                Readout {
                    id: pct_text
                    x: 32
                    height: 32
                    verticalAlignment: Text.AlignVCenter
                    text: hud.has_context ? String(root.current.context_pct) : "--"
                    color: hud.tone
                    font.pixelSize: 34
                }

                Readout {
                    x: pct_text.x + pct_text.width + 2
                    y: 2
                    text: "%"
                    color: root.hl_t
                    font.pixelSize: 12
                }

                SkewBar {
                    y: 36
                    x: 5
                    width: parent.width - 10
                    value: hud.has_context ? root.current.context_pct / 100 : 0
                    on_color: hud.tone
                }

                Caps {
                    y: 53
                    text: "CONTEXT"
                }
            }

            Rectangle {
                x: hud.unit_width * 1.25 + 14
                y: 10
                width: 1
                height: parent.height - y - 4
                color: root.hairline_dim
            }

            Item {
                x: hud.unit_width * 1.25 + 29
                y: 10
                width: hud.unit_width
                height: parent.height - y

                Row {
                    height: 32
                    spacing: 7

                    Readout {
                        anchors.verticalCenter: parent.verticalCenter
                        text: hud.has_context ? Fmt.fmt_tokens(root.current.context_used).toUpperCase() : "--"
                        font.pixelSize: 28
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 22
                        color: root.hl
                    }

                    Readout {
                        anchors.verticalCenter: parent.verticalCenter
                        text: hud.has_context ? Fmt.fmt_tokens(root.current.context_window).toUpperCase() : "--"
                        color: root.hl_t
                        font.pixelSize: 28
                    }
                }

                Caps {
                    y: 35
                    width: parent.width
                    elide: Text.ElideRight
                    text: hud.has_context ? Fmt.fmt_tokens(Math.max(0, root.current.context_window - root.current.context_used)).toUpperCase() + " REMAINING" : "NO AMMO DATA"
                    color: hud.tone
                    font.letterSpacing: 1
                }

                Caps {
                    y: 53
                    text: "TOKENS"
                }
            }

            Rectangle {
                x: hud.unit_width * 2.25 + 43
                y: 10
                width: 1
                height: parent.height - y - 4
                color: root.hairline_dim
            }

            Item {
                x: hud.unit_width * 2.25 + 58
                y: 10
                width: hud.unit_width
                height: parent.height - y
                readonly property color state_tone: root.current ? Fmt.state_color(root.current.state, root.colors) : root.hl

                Readout {
                    id: held_value
                    height: 32
                    verticalAlignment: Text.AlignVCenter
                    text: hud.held.value
                    color: parent.state_tone
                    font.pixelSize: 28
                }

                Readout {
                    x: held_value.width + 3
                    y: 5
                    text: hud.held.unit
                    color: root.hl_t
                    font.pixelSize: 12
                }

                Caps {
                    y: 35
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.current ? Hev.since_text(root.current.since * 1000, root.now_ms(), date => TimeFormat.format(date)) : ""
                    color: root.hl
                    font.letterSpacing: 1
                }

                Caps {
                    y: 53
                    text: root.current ? (root.current.state || "idle").toUpperCase() : ""
                }
            }
        }

        MenuFooter {
            id: footer
            width: parent.width
            text: root.sessions.length > 0 ? "h/l slot · j/k agent · Enter focus · ? help · q close" : "? help · q close"
        }
    }
}
