import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.features.bar

// NeoVim's lualine buffers, animated as Vim moves: nothing glides. The block cursor jumps onto the focused buffer's
// number, a visual selection runs out over its apps a cell at a time, a new buffer is typed and a closed one
// backspaced.
AnimatedLook {
    id: root

    // One app's cell along the run.
    readonly property int step: 22
    readonly property int lead: root.vertical ? 2 : 4
    readonly property int arrow: root.vertical ? 8 : Math.round(root.bar_height * 0.4)
    // The chevron cut into a lit buffer's leading edge, shallow enough to stay clear of the number.
    readonly property int notch: root.vertical ? 0 : root.lead + 2
    readonly property color accent: SubmapState.bar_color
    // The style's visual background with a little of the mode colour, or it barely shows on the bar's own fill.
    readonly property color visual: Qt.tint(Theme.ui_visual_bg, Qt.alpha(root.accent, 0.22))
    readonly property color hover_fill: Qt.tint(Style.bar_side_bg, Qt.alpha(Theme.ui_visual_bg, 0.75))
    readonly property color wrong: Theme.red

    readonly property string fill_key: !root.vertical && root.host.bar_edge ? LualineState.key_of(root.host.screen_name, root.host.bar_edge) : ""
    readonly property color first_fill: {
        const cell = root.cell_at(0);
        return cell ? cell.start_fill : "transparent";
    }
    readonly property color last_fill: {
        const cell = root.cell_at(root.cell_count - 1);
        return cell ? cell.end_fill : "transparent";
    }

    function publish() {
        if (root.fill_key === "") return;
        LualineState.set_first_fill(root.fill_key, root.first_fill);
        LualineState.set_last_fill(root.fill_key, root.last_fill);
    }

    onFill_keyChanged: root.publish()
    onFirst_fillChanged: root.publish()
    onLast_fillChanged: root.publish()
    // The mode chip and the island cap keep reading these after the look is gone.
    Component.onDestruction: {
        if (root.fill_key === "") return;
        LualineState.set_first_fill(root.fill_key, Qt.rgba(0, 0, 0, 0));
        LualineState.set_last_fill(root.fill_key, Qt.rgba(0, 0, 0, 0));
    }

    lualine_fill: true
    thick: root.bar_height
    implicitHeight: root.vertical ? root.length : root.bar_height
    glyph: root.compact ? 14 : 16
    icon_gap: root.step - root.glyph
    // No less than the longest `present_ms` of a cell.
    cell_ms: 330
    icon_ms: 260
    room_ms: 80

    delegate: AnimatedCell {
        id: cell

        readonly property int number_len: root.vertical ? 20 : Math.ceil(label_metrics.advanceWidth) + 8
        // Where the apps' cells start.
        readonly property int block_end: root.lead + cell.number_len
        readonly property real run: icons.length > 0 ? Math.round(icons.length) + root.icon_gap : 0
        readonly property real full: cell.block_end + cell.run + root.arrow + 2

        // What is typed for this buffer: its number, then one app at a time.
        readonly property int chars: 1 + Math.min(cell.icon_keys.entries.length, cell.cap)
        readonly property int typed: cell.present >= 1 ? cell.chars : Math.floor(cell.present * cell.chars + 0.0001)
        readonly property bool typing: cell.present > 0 && cell.present < 1
        readonly property int typed_end: cell.typed === 0 ? root.lead : cell.block_end + (cell.typed - 1) * root.step

        // A hovered buffer is lit over its whole width.
        readonly property bool hover_lit: cell.hovered && !cell.focused
        readonly property bool lit: cell.focused || cell.hover_lit
        readonly property int selected: Math.round(selection.value * cell.icon_keys.entries.length)
        readonly property real selected_len: cell.hover_lit || selection.value >= 1 ? cell.run : Math.min(cell.selected * root.step, cell.run)
        readonly property color cursor_fill: cell.hover_lit ? root.hover_fill : cell.special ? cell.mark : root.accent
        readonly property color selection_fill: cell.hover_lit ? root.hover_fill : root.visual
        readonly property bool is_first: cell.index === 0
        readonly property bool is_last: cell.index === root.cell_count - 1
        // The last buffer, lit, runs flat into the island's cap.
        readonly property bool flat_end: cell.lit && cell.is_last
        readonly property bool tipped: !cell.flat_end && (cell.lit || cell.selected_len > 0)
        readonly property real tip_at: cell.block_end + cell.selected_len
        readonly property color start_fill: cell.lit ? cell.cursor_fill : "transparent"
        readonly property color end_fill: !cell.lit ? "transparent" : cell.selected_len > 0 ? cell.selection_fill : cell.cursor_fill

        // A point or a box given along and across the bar.
        function point(along, across) {
            return root.vertical ? Qt.point(across, along) : Qt.point(along, across);
        }

        look: root
        present_ms: 45 * cell.chars + 40
        extent: cell.typing ? cell.typed_end + label_metrics.digit + 2 : cell.present >= 1 ? cell.full : 0

        onFocusedChanged: selection.run(cell.focused ? 1 : 0, cell.focused ? 35 * Math.max(1, cell.icon_keys.entries.length) : 70)
        Component.onCompleted: selection.value = cell.focused ? 1 : 0

        Progress {
            id: selection
            live: root.live
        }

        TextMetrics {
            id: label_metrics
            // The block cursor that types is one digit wide.
            readonly property int digit: root.vertical ? 18 : Math.ceil(digit_metrics.advanceWidth)
            text: cell.label
            font: number.font
        }

        TextMetrics {
            id: digit_metrics
            text: "0"
            font: number.font
        }

        // A filled box given along the bar, over the bar's whole thickness.
        component Band: Rectangle {
            property real from: 0
            property real to: 0
            property color fill: Style.bar_side_bg
            visible: to > from
            x: root.vertical ? 0 : from
            y: root.vertical ? from : 0
            width: root.vertical ? root.thick : to - from
            height: root.vertical ? to - from : root.thick
            color: Style.island_fill(fill)
        }

        // A filled polygon of [along, across] points. Nothing is built while it is not wanted, since a shape with no
        // area can still leave a hairline.
        component Wedge: Loader {
            id: wedge
            property var points: []
            property color fill: "transparent"
            sourceComponent: Shape {
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillColor: Style.island_fill(wedge.fill)
                    PathPolyline {
                        path: wedge.points.concat([wedge.points[0]]).map(p => cell.point(p[0], p[1]))
                    }
                }
            }
        }

        // The fills lie side by side, never stacked, and on a translucent island the buffers paint their own
        // background too, which the island leaves out behind them.
        Item {
            anchors.fill: parent

            Band {
                visible: cell.lit && (cell.is_first || root.notch === 0)
                from: 0
                to: Math.min(cell.block_end, cell.extent)
                fill: cell.cursor_fill
            }

            Wedge {
                active: cell.lit && !cell.is_first && root.notch > 0 && cell.extent >= cell.block_end
                points: [[0, 0], [cell.block_end, 0], [cell.block_end, root.thick], [0, root.thick], [root.notch, root.thick / 2]]
                fill: cell.cursor_fill
            }

            Wedge {
                active: Style.islands_translucent && cell.lit && !cell.is_first && root.notch > 0 && cell.extent >= cell.block_end
                points: [[0, 0], [root.notch, root.thick / 2], [0, root.thick]]
                fill: Style.bar_side_bg
            }

            Band {
                visible: Style.islands_translucent && !cell.lit && to > from
                to: Math.min(cell.block_end, cell.extent)
            }

            Band {
                from: cell.block_end
                to: Math.min(cell.flat_end ? cell.extent : cell.tip_at, cell.extent)
                fill: cell.selection_fill
            }

            // The powerline tip that ends the selection, or the cursor block of a buffer with nothing selected yet.
            Wedge {
                active: cell.tipped && cell.extent >= cell.tip_at + root.arrow
                points: [[cell.tip_at, 0], [cell.tip_at + root.arrow, root.thick / 2], [cell.tip_at, root.thick]]
                fill: cell.selected_len > 0 ? cell.selection_fill : cell.cursor_fill
            }

            Wedge {
                active: Style.islands_translucent && cell.tipped && cell.extent >= cell.tip_at + root.arrow
                points: [[cell.tip_at, 0], [cell.extent, 0], [cell.extent, root.thick], [cell.tip_at, root.thick], [cell.tip_at + root.arrow, root.thick / 2]]
                fill: Style.bar_side_bg
            }

            Band {
                visible: Style.islands_translucent && !cell.tipped && !cell.flat_end && to > from
                from: cell.tip_at
                to: cell.extent
            }
        }

        Text {
            id: number
            visible: cell.typed >= 1
            x: root.vertical ? 0 : root.lead
            y: root.vertical ? root.lead : 0
            width: root.vertical ? root.thick : cell.number_len
            height: root.vertical ? cell.number_len : root.thick
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: cell.label
            color: cell.focused ? Theme.bg_core : cell.tone({ attention: root.wrong, shown: Theme.theme_primary, empty: Style.text_muted, rest: Style.text_dim })
            font.family: Style.bar_font_family
            font.pixelSize: Style.bar_font_size
            font.bold: true
        }

        // The cursor that types a new buffer and backspaces a closed one.
        Rectangle {
            visible: cell.typing
            x: root.vertical ? (root.thick - width) / 2 : cell.typed_end
            y: root.vertical ? cell.typed_end : (root.thick - height) / 2
            width: root.vertical ? 10 : label_metrics.digit
            height: 18
            color: root.accent
        }

        // The alert: a diagnostic undercurl, marching while the mark lasts on AC power.
        Item {
            visible: cell.attention && cell.present >= 1
            x: root.lead
            y: (root.vertical ? cell.block_end : root.thick) - 5
            width: root.vertical ? root.thick - 2 * root.lead : cell.block_end + cell.run - root.lead
            height: 5
            clip: true

            Canvas {
                id: curl
                // One period spare to march through.
                width: parent.width + 6
                height: 5
                onWidthChanged: curl.requestPaint()
                onPaint: {
                    const ctx = curl.getContext("2d");
                    ctx.reset();
                    ctx.strokeStyle = String(root.wrong);
                    ctx.lineWidth = 1.3;
                    ctx.beginPath();
                    for (let px = 0; px <= curl.width; px++) {
                        const py = 2.5 + 1.5 * Math.sin(px * Math.PI / 3);
                        if (px === 0) ctx.moveTo(px, py);
                        else ctx.lineTo(px, py);
                    }
                    ctx.stroke();
                }

                Connections {
                    target: root
                    function onWrongChanged() { curl.requestPaint(); }
                }
            }

            Loader {
                active: cell.alert_live
                onActiveChanged: if (!active) curl.x = 0
                sourceComponent: Item {
                    NumberAnimation {
                        running: true
                        target: curl
                        property: "x"
                        from: 0
                        to: -6
                        duration: 420
                        loops: Animation.Infinite
                    }
                }
            }
        }

        AnimatedIcons {
            id: icons
            readonly property int inset: root.icon_gap / 2
            cell: cell
            x: root.vertical ? Math.round((root.thick - root.glyph) / 2) : cell.block_end + icons.inset
            y: root.vertical ? cell.block_end + icons.inset : Math.round((root.thick - root.glyph) / 2)
            more_room: root.vertical ? 14 + root.icon_gap : root.step
            more.visible: more.opacity > 0 && cell.present >= 1
            more.leftPadding: root.vertical ? 0 : -root.icon_gap
            more.topPadding: root.vertical ? -root.icon_gap : 0
            more.color: Style.text_dim
            more.font.pixelSize: 12
            more.font.bold: true

            delegate: AnimatedIcon {
                id: app
                run: icons

                art.visible: cell.present >= 1 || app.index < cell.typed - 1
                icon.icon_opacity: app.leaving ? 0.55 : cell.focused || cell.active ? 1 : 0.7

                // Put: a yank highlight that fades. Delete: a red mark, then the line closes up.
                Rectangle {
                    parent: app
                    z: -1
                    visible: app.leaving ? !cell.leaving : app.arriving
                    x: root.vertical ? -(root.thick - root.glyph) / 2 : -icons.inset
                    y: root.vertical ? -icons.inset : -(root.thick - root.glyph) / 2
                    width: root.vertical ? root.thick : Math.min(root.step, app.along)
                    height: root.vertical ? Math.min(root.step, app.along) : root.thick
                    color: app.leaving ? Qt.alpha(root.wrong, 0.6) : Qt.alpha(Theme.theme_secondary, 0.6 * (1 - app.present))
                }
            }
        }
    }
}
