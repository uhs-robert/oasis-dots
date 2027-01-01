import QtQuick
import QtQuick.Shapes
import qs.theme
import "Switching.js" as Switching

// Oasis's constellation: a star per workspace with its apps beside it (below it in a column), stars linked across the
// gaps, the focused one a sand sparkle. A switch sends a shooting star along the sky to it.
AnimatedLook {
    id: root

    // Along the bar from a cell's start: the star's centre, where the apps begin, and the room the next link takes.
    readonly property int star_along: root.vertical ? 11 : 10
    readonly property int apps_along: 23
    readonly property int link_room: root.vertical ? 10 : 12
    // Cut from the link room after the last cell, which has no link there.
    readonly property int end_trim: 6
    readonly property int mid: Math.floor(root.thick / 2)
    // The focus flare swells the star 3 px past its radius of 9, which a thin bar has no room for.
    readonly property real flare_scale: Switching.clamp((root.mid - 12) / 3, 0, 1)
    readonly property color sand: Theme.theme_secondary
    readonly property color alarm: Theme.theme_label
    readonly property var lifts: [0, -3, 2, -2, 3]

    // The shooting star has arrived.
    signal landed()

    function unit(value) {
        return Switching.clamp(value, 0, 1);
    }

    function out_cubic(t) {
        return 1 - Math.pow(1 - t, 3);
    }

    function out_back(t) {
        const overshoot = 1.9;
        return 1 + (overshoot + 1) * Math.pow(t - 1, 3) + overshoot * Math.pow(t - 1, 2);
    }

    function blend(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
    }

    // A point given along and across the bar.
    function point(along, across) {
        return root.vertical ? Qt.point(across, along) : Qt.point(along, across);
    }

    function along_of(at) {
        return root.vertical ? at.y : at.x;
    }

    function star_point(cell) {
        return root.point((root.vertical ? cell.y : cell.x) + root.star_along, cell.across);
    }

    // A four-point sparkle of radius r about the origin.
    function sparkle(r) {
        const k = r * 0.18;
        const p = (x, y) => x.toFixed(2) + " " + y.toFixed(2);
        return "M" + p(0, -r) + "Q" + p(k, -k) + " " + p(r, 0) + "Q" + p(k, k) + " " + p(0, r) + "Q" + p(-k, k) + " " + p(-r, 0) + "Q" + p(-k, -k) + " " + p(0, -r) + "Z";
    }

    thick: root.vertical ? root.column_width : root.row_height
    glyph: root.compact ? 15 : 17
    icon_gap: 3
    pad: 2
    implicitWidth: root.vertical ? root.thick : Math.max(0, root.length - root.end_trim) + 2 * root.pad
    implicitHeight: root.vertical ? Math.max(0, root.length - root.end_trim) + 2 * root.pad : root.row_height

    cell_ms: 640
    icon_ms: 340
    room_ms: 220
    gain_ms: 320
    loss_ms: 260

    onFocus_moved: (from, to) => {
        if (from) comet.launch(from, to);
    }

    component Disc: Rectangle {
        property real r: 3
        x: -r
        y: -r
        width: r * 2
        height: r * 2
        radius: r
    }

    delegate: AnimatedCell {
        id: cell

        readonly property Item previous: cell.index > 0 ? root.cell_at(cell.index - 1) : null
        // A special workspace has no number to lift by, so it goes by its id.
        readonly property real across: root.mid + root.lifts[Math.abs(cell.modelData.id) % root.lifts.length]
        // The room between the star and its apps, which opens and closes with the first of them.
        readonly property real lead: (root.apps_along - root.star_along - 6) * root.unit(icons.length / root.glyph)
        // The cell up to the end of its apps: what lights under a dragged window.
        readonly property real filled: root.star_along + 6 + cell.lead + icons.length
        // A workspace that appears: the row opens and the link draws out, the star ignites, then the apps rise.
        readonly property real opened: root.out_cubic(root.unit(cell.present / 0.5))
        readonly property real ignite: root.unit((cell.present - 0.45) / 0.3)
        readonly property real apps_out: root.unit((cell.present - 0.68) / 0.32)
        // 1 while focused, from the first frame, and eased back once the focus has gone.
        readonly property real warm: cell.focused ? 1 : Math.pow(1 - cell.lost, 3)
        property real rest_radius: cell.attention ? 7.5 : cell.empty ? 3 : cell.shown ? 7.5 : 6.5
        readonly property real base_radius: cell.rest_radius + (9 - cell.rest_radius) * cell.warm
        readonly property real flare: {
            if (!cell.focused || cell.gained >= 1) return 0;
            const ms = cell.gained * root.gain_ms;
            if (ms < 90) return 0.5 + 2.5 * (1 - Math.pow(1 - ms / 90, 2));
            const t = root.unit((ms - 90) / 230);
            return 3 * (1 - (t < 0.5 ? 2 * t * t : 1 - Math.pow(2 - 2 * t, 2) / 2));
        }
        readonly property real radius: (cell.base_radius + cell.flare * root.flare_scale) * (cell.leaving ? cell.ignite : root.out_back(cell.ignite))
        readonly property bool lit_star: !cell.empty || cell.focused || cell.attention
        // The alert's phase, 0 to 1 and round again while it runs.
        property real wave: 0
        readonly property real sway: cell.alert_live ? Math.sin(cell.wave * 2 * Math.PI) : 0
        readonly property color star_ink: root.blend(cell.tone({ attention: root.alarm, focused: root.sand, shown: root.host.shown_color(Theme.theme_secondary_strong), rest: Theme.theme_primary_light }), root.sand, cell.warm)

        // The link in, measured from this cell's start, which is `link_room` past the end of the one before.
        readonly property bool previous_full: !!cell.previous && !cell.previous.empty
        readonly property real link_from_along: cell.previous_full ? 3 - root.link_room : -root.link_room
        property real link_from_across: !cell.previous ? cell.across : root.vertical && cell.previous_full ? root.mid : cell.previous.across
        // Waits for the star before to finish arriving, and draws back as that star goes.
        property real link_gate: !cell.previous ? 1 : cell.previous_full ? cell.previous.apps_out : cell.previous.ignite
        readonly property real link_out: root.unit((cell.present - 0.08) / 0.42) * cell.link_gate
        readonly property bool link_solid: cell.lit_star && !!cell.previous && cell.previous.lit_star
        readonly property point link_start: root.point(cell.link_from_along, cell.link_from_across)
        readonly property point link_tip: root.point(cell.link_from_along + (root.star_along - cell.base_radius - 3 - cell.link_from_along) * cell.link_out, cell.link_from_across + (cell.across - cell.link_from_across) * cell.link_out)

        look: root
        extent: (cell.filled + root.link_room) * cell.opened
        body: root.place(0, -cell.reach, cell.filled + 4, root.thick + 2 * cell.reach)
        body_radius: 4

        Behavior on rest_radius {
            enabled: root.live
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        Behavior on link_gate {
            enabled: root.live
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        Behavior on link_from_across {
            enabled: root.live
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Stepped at 30 fps: an animation would repaint the whole bar at the display's rate for as long as the mark lasts.
        Timer {
            running: cell.alert_live
            interval: 33
            repeat: true
            onTriggered: cell.wave = (cell.wave + interval / 1300) % 1
            onRunningChanged: if (!running) cell.wave = 0
        }

        // The ring the shooting star leaves as it lands.
        Progress {
            id: ring
            live: root.live
            easing.type: Easing.OutCubic
        }

        Connections {
            target: root
            function onLanded() {
                if (cell.focused) ring.replay(380);
            }
        }

        Shape {
            visible: !!cell.previous && cell.link_out > 0.02
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 1
                strokeColor: Qt.alpha(Theme.theme_primary, cell.link_solid ? 0.55 : 0.4)
                fillColor: "transparent"
                strokeStyle: cell.link_solid ? ShapePath.SolidLine : ShapePath.DashLine
                dashPattern: [2, 3]
                startX: cell.link_start.x
                startY: cell.link_start.y
                PathLine {
                    x: cell.link_tip.x
                    y: cell.link_tip.y
                }
            }
        }

        Item {
            id: star
            readonly property point centre: root.point(root.star_along, cell.across)
            x: star.centre.x
            y: star.centre.y

            // The flash of a star igniting or going out.
            Disc {
                readonly property real flash: Math.sin(Math.PI * cell.ignite)
                visible: flash > 0.02
                r: 3 + 6 * flash
                color: Qt.alpha(Theme.theme_primary_light, 0.26 * flash)
            }

            Disc {
                visible: cell.warm > 0.01
                r: 10
                color: Qt.alpha(root.sand, 0.1 * cell.warm * cell.ignite)
            }

            Disc {
                visible: cell.warm > 0.01
                r: 5.5
                color: Qt.alpha(root.sand, 0.18 * cell.warm * cell.ignite)
            }

            Disc {
                visible: ring.value < 0.98
                r: 7 + 7 * ring.value
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(root.sand, 0.7 * (1 - ring.value))
            }

            // The alert's ring: still on battery, breathing on AC.
            Disc {
                visible: cell.attention
                opacity: cell.ignite
                r: 10.5 + 1.2 * cell.sway
                color: Qt.alpha(root.alarm, 0.08 + 0.05 * (1 + cell.sway))
                border.width: 1
                border.color: Qt.alpha(root.alarm, 0.65)
            }

            // An empty workspace: a faint ring.
            Disc {
                visible: !cell.lit_star && cell.base_radius < 3.4
                r: 3 * cell.ignite
                color: "transparent"
                border.width: 1.2
                border.color: cell.hovered ? Theme.fg_strong : Theme.fg_dim
            }

            Shape {
                visible: (cell.lit_star || cell.base_radius >= 3.4) && cell.radius > 0.3
                rotation: cell.focused ? -24 * (1 - root.out_cubic(cell.gained)) : 0
                preferredRendererType: Shape.CurveRenderer

                // A scale, so that the alert's loop does not rebuild the path at every step.
                transform: Scale {
                    xScale: 1 + 0.3 * cell.sway
                    yScale: 1 - 0.3 * cell.sway
                }

                ShapePath {
                    strokeWidth: -1
                    fillColor: cell.star_ink
                    PathSvg { path: root.sparkle(Math.max(0.3, cell.radius)) }
                }
            }

            Disc {
                visible: cell.focused && cell.ignite >= 1
                r: 1.4
                color: Theme.fg_strong
            }

            Text {
                x: cell.focused ? 5 : 4
                // Held on the bar, which the label of a lifted star can pass on a thin one.
                y: Math.max(-cell.across, -implicitHeight - (cell.focused ? 3 : 2))
                opacity: cell.ignite
                text: cell.label
                color: cell.tone({ attention: root.alarm, focused: root.sand, hovered: Theme.fg_strong, empty: Theme.fg_muted, rest: Theme.fg_dim })
                font.family: Style.bar_font_family
                font.pixelSize: 9
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        AnimatedIcons {
            id: icons
            // How far the "+N" has its room, 0 to 1.
            readonly property real more_part: icons.length > 0 ? root.unit((icons.length + root.icon_gap - icons.starts[icons.starts.length - 1]) / icons.more_room) : 0
            cell: cell
            x: root.vertical ? Math.round((root.thick - root.glyph) / 2) : root.apps_along
            y: root.vertical ? root.apps_along : Math.round((root.thick - root.glyph) / 2)
            more_room: root.vertical ? 11 : Math.max(14, Math.ceil(icons.more.implicitWidth) + 2)
            more.opacity: icons.more_part * cell.apps_out
            more.color: Theme.fg_dim
            more.font.pixelSize: 9
            more.font.weight: Font.DemiBold

            delegate: AnimatedIcon {
                id: app
                run: icons

                readonly property real shown_part: Math.min(app.present, cell.apps_out)
                // Opening, it rises over the horizon; closing, it sets.
                readonly property real risen: app.leaving || cell.leaving ? app.shown_part * app.shown_part : root.out_cubic(app.shown_part)
                readonly property real glint: app.arriving ? Math.sin(Math.PI * root.unit((app.shown_part - 0.45) / 0.55)) : 0

                art.opacity: app.risen * Math.min(1, app.room * 1.6)
                art.transform: Translate { y: (1 - app.risen) * 8 }
                icon.icon_opacity: cell.focused || cell.hovered ? 1 : 0.75

                Shape {
                    visible: app.glint > 0.03
                    x: root.glyph - 2
                    y: 2
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: -1
                        fillColor: Theme.fg_strong
                        PathSvg { path: root.sparkle(0.4 + 5 * app.glint) }
                    }
                }
            }
        }
    }

    // The shooting star: from the star that lost the focus, past the stars between, to the one that gained it.
    Item {
        id: comet
        // Above the cells.
        z: 3
        // Cells, read live so the path follows a row that shifts, and the point a retarget left from.
        property var path: []

        function point_of(entry) {
            return entry.ws_key !== undefined ? root.star_point(entry) : entry;
        }

        function position(t) {
            const points = comet.path.filter(entry => !!entry).map(comet.point_of);
            if (points.length < 2) return points[0] || Qt.point(0, 0);
            const lengths = points.slice(1).map((to, i) => Math.hypot(to.x - points[i].x, to.y - points[i].y));
            let left = root.unit(t) * lengths.reduce((sum, length) => sum + length, 0);
            let i = 0;
            while (i < lengths.length - 1 && left > lengths[i]) left -= lengths[i++];
            const part = lengths[i] > 0 ? Math.min(1, left / lengths[i]) : 1;
            return Qt.point(points[i].x + (points[i + 1].x - points[i].x) * part, points[i].y + (points[i + 1].y - points[i].y) * part);
        }

        function launch(from, to) {
            const start = flight.running ? comet.position(flight.value) : root.star_point(from);
            const first = root.along_of(start), last = root.along_of(root.star_point(to));
            const between = [];
            for (let i = 0; i < root.cell_count; i++) {
                const cell = root.cell_at(i);
                if (!cell || cell === to || cell.leaving) continue;
                const along = root.along_of(root.star_point(cell));
                if (along > Math.min(first, last) + 3 && along < Math.max(first, last) - 3) between.push(cell);
            }
            if (last < first) between.reverse();
            comet.path = [start].concat(between, [to]);
            flight.replay(280);
        }

        Progress {
            id: flight
            live: root.live
            easing.type: Easing.InOutSine
            onFinished: root.landed()
        }

        Loader {
            active: flight.running
            sourceComponent: Item {
                Repeater {
                    model: 12

                    Rectangle {
                        required property int index
                        readonly property real behind: flight.value - index * 0.028
                        readonly property point at: comet.position(behind)
                        readonly property real size: index === 0 ? 3.6 : 3 - index * 0.22
                        visible: behind >= 0
                        x: at.x - size / 2
                        y: at.y - size / 2
                        width: size
                        height: size
                        radius: size / 2
                        color: index === 0 ? Theme.fg_strong : root.sand
                        opacity: index === 0 ? 1 : 0.8 * (1 - index / 12)
                    }
                }

                Rectangle {
                    readonly property point at: comet.position(flight.value)
                    x: at.x - 5
                    y: at.y - 5
                    width: 10
                    height: 10
                    radius: 5
                    color: Qt.alpha(root.sand, 0.28)
                }
            }
        }
    }
}
