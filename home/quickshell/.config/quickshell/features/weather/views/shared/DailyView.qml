import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.ui.frames
import qs.theme
import qs.features.weather
import qs.features.weather.views.battle
import qs.features.weather.views.bench
import qs.features.weather.views.lsp
import qs.features.weather.views.hero
import qs.features.weather.views.oasis
import qs.features.weather.views.memcard
import qs.features.weather.views.reticle
import qs.features.weather.views.mode7
import qs.features.weather.views.pokedex
import qs.features.weather.views.scan
import qs.features.weather.views.status
import qs.features.weather.views.towers
import qs.features.weather.views.watch
import qs.features.weather.views.weatherstar
import qs.features.weather.views.wttr
import qs.styles.metroid.widgets
import qs.styles.nes.widgets
import qs.styles.ps2.widgets
import qs.features.popups

// One column per day in a window of up to five that the popup scrolls with day_cursor.
// A style may restyle columns freely but days always run left to right, horizontal table style.
// sub 0: temp band + precip chance. 1: wind. 2: UV. 3: sunshine.
Item {
    id: root

    property int day_cursor: 0
    property int first_day: 0
    property int sub: 0
    // Called with the clicked day index; the popup owns day_cursor, so clicks report up rather than assign it locally.
    property var on_select: function (i) {}

    readonly property var sub_names: ["Temp & Precip", "Wind", "UV", "Sunshine"]
    // Temperature ranges as 1px altitude ladders with rungs.
    readonly property bool ladder: Style.weather_header === "scope"
    readonly property bool thin_range: Style.range_line || root.ladder
    // GoldenEye: day names in briefing caps.
    readonly property bool mission: Style.weather_header === "watch"
    // PS1: each column headed by its memory card save block in place of the icon.
    readonly property bool save_blocks: Style.weather_header === "memcard"
    // CRT: WeatherStar 4000 "Extended Forecast" panels.
    readonly property bool ws_panels: Style.weather_header === "weatherstar"
    // PS2: days as translucent towers.
    readonly property bool tower_columns: Style.weather_header === "towers"
    readonly property int tower_labels_h: Math.round(Style.font_size * 3.4)
    // Metroid: scan brackets lock onto the selected day.
    readonly property bool scan: Style.weather_header === "scan"
    // Game Boy: days as a Game Boy Camera photo strip with hi/lo range bars on the week's scale.
    readonly property bool camera: Style.weather_header === "pokedex"
    // Oasis: range pills over a horizon of weekday names, the selected day rising in sand.
    readonly property bool dunes: Style.weather_header === "oasis"
    // Modern: raised day columns with a pill label and a range track.
    readonly property bool pill_columns: Style.weather_header === "hero"
    // Each layout's own Temp & Precip column; the placeholders stay off (false &&) until their column draws something.
    readonly property bool watch_columns: Style.weather_header === "watch"

    readonly property bool lsp_columns: Style.weather_header === "lsp"

    readonly property bool scan_columns: Style.weather_header === "scan"

    readonly property bool battle_columns: Style.weather_header === "battle"

    readonly property bool memcard_columns: Style.weather_header === "memcard"

    readonly property bool mode7_columns: Style.weather_header === "mode7"

    readonly property bool reticle_columns: Style.weather_header === "reticle"

    readonly property bool bench_columns: Style.weather_header === "bench"
    // Bench keeps a day marked when a shorter forecast leaves the popup's cursor past the end.
    readonly property int bench_cursor: Math.max(0, Math.min(WeatherState.days.length - 1, root.day_cursor))

    readonly property bool custom_column: root.ws_panels || root.tower_columns || root.camera || root.dunes || root.pill_columns
        || root.watch_columns || root.lsp_columns || root.scan_columns || root.battle_columns || root.memcard_columns || root.mode7_columns
        || root.reticle_columns || root.bench_columns
    // NES: each column in a Dragon Quest window with a cursor on the selected day.
    readonly property bool dq: Style.weather_header === "battle"
    // SNES: columns standing on a Mode 7 floor.
    readonly property bool mode7: Style.weather_header === "mode7"
    readonly property bool floor_shown: root.mode7 && root.visible && Popups.open_name === "weather"
    // Terminal: `curl wttr.in`, the window as one box-drawn table.
    readonly property bool wttr_table: Style.weather_header === "wttr"
    // Half-Life: HL1 weapon-slot buckets, the selected day open wider.
    readonly property bool hev_slots: Style.weather_header === "hev"
    // FF7: the days as linked materia slots.
    readonly property bool materia_slots: Style.weather_header === "status"
    // Views that draw the whole window themselves instead of the day row.
    readonly property bool row_replaced: root.wttr_table || root.hev_slots || root.materia_slots

    onFloor_shownChanged: {
        if (!floor_loader.item) return;
        if (root.floor_shown) floor_loader.item.run();
        else floor_loader.item.stop();
    }

    function day_label(day, i) {
        const ddd = Qt.formatDate(new Date(day.date + "T00:00:00"), "ddd").toUpperCase();
        if (root.mission) return day.weekday.toUpperCase();
        if (root.dq) return i === 0 ? "NOW" : ddd;
        return day.weekday;
    }

    FontMetrics {
        id: label_metrics
        font.family: Style.font_family
        font.pixelSize: Style.fs(-2)
    }

    FontMetrics {
        id: table_metrics
        font.family: Style.font_family
        font.pixelSize: Style.fs(-4)
    }

    FontMetrics {
        id: small_metrics
        font.family: Style.font_family
        font.pixelSize: Style.fs(-5)
    }

    // Columns that fit without clipping their widest label, capped at five.
    readonly property int fit_days: {
        const f = [label_metrics.font, table_metrics.font];
        const dq_w = root.dq ? 2 * (small_metrics.advanceWidth(Style.row_cursor) + 3) : 0;
        if (root.hev_slots) return Math.max(1, Math.min(5, 1 + Math.floor((root.width - 100) / 52)));
        const col = Style.weather_header === "wttr" ? table_metrics.advanceWidth("─") * 8 - 4
            : Style.weather_header === "status" ? Math.max(table_metrics.advanceWidth("Today"), table_metrics.advanceWidth("100%"), 44) + 6
            : root.dq ? Math.max(label_metrics.advanceWidth("100%"), label_metrics.advanceWidth("WED") + dq_w) + 16
            // Room for a 3x-scale 24x18 photo (72x54) plus its frame.
            : root.camera ? 24 * 3 + 18 + 8
            : Math.max(label_metrics.advanceWidth("Today"), label_metrics.advanceWidth("100%")) + 8;
        // Reserve room for the row-label column ("WIND" is the widest), matching MateriaSlots' own label_w.
        const status_label_w = Math.max(40, small_metrics.advanceWidth("WIND") + 12);
        const room = Style.weather_header === "status" ? root.width - status_label_w : root.width + 4;
        return Math.max(1, Math.min(5, Math.floor(room / (col + 4))));
    }
    readonly property var window_days: WeatherState.days.slice(root.first_day, root.first_day + root.fit_days)

    readonly property int bar_area_h: 170
    readonly property int headroom: 18
    readonly property int footroom: 18
    readonly property int band_range_h: root.bar_area_h - root.headroom - root.footroom
    readonly property int icon_size: 64

    readonly property var week_temp_range: {
        const days = WeatherState.days;
        if (!days || days.length === 0) return { min: 0, max: 1 };
        let lo = Math.min(...days.map(d => d.min));
        let hi = Math.max(...days.map(d => d.max));
        if (hi <= lo) hi = lo + 1;
        const pad = Math.max(1, (hi - lo) * 0.12);
        return { min: lo - pad, max: hi + pad };
    }

    // Oasis scales its floating bars to the days in view, so the warmest sits right under its icon.
    readonly property var window_temp_range: {
        const days = root.window_days;
        if (!days || days.length === 0) return { min: 0, max: 1 };
        const lo = Math.min(...days.map(d => d.min));
        const hi = Math.max(...days.map(d => d.max));
        return { min: lo, max: Math.max(hi, lo + 1) };
    }

    function inner_top_y(day) {
        const r = root.week_temp_range;
        return root.headroom + (r.max - day.max) / (r.max - r.min) * root.band_range_h;
    }

    function inner_bottom_y(day) {
        const r = root.week_temp_range;
        return root.headroom + (r.max - day.min) / (r.max - r.min) * root.band_range_h;
    }

    readonly property real week_low: WeatherState.days.length > 0 ? Math.min(...WeatherState.days.map(d => d.min)) : 0
    readonly property real week_high: WeatherState.days.length > 0 ? Math.max(...WeatherState.days.map(d => d.max)) : 1

    readonly property real wind_max: {
        const days = WeatherState.days;
        if (!days || days.length === 0) return 1;
        return Math.max(1, ...days.map(d => d.wind_gusts_max));
    }

    Loader {
        id: floor_loader
        active: root.mode7
        x: day_row.x
        y: day_row.y + day_row.height * 0.42
        width: day_row.width
        height: day_row.height * 0.58
        sourceComponent: Mode7Floor {}
        onLoaded: if (root.floor_shown) floor_loader.item.run()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        Text {
            visible: root.ws_panels && root.window_days.length > 0
            text: "Extended Forecast"
            color: Style.pal.secondary
            font.family: Style.font_family
            font.pixelSize: Style.fs(-3)
            style: Text.Outline
            styleColor: Style.pal.bg_shadow
        }

        BenchRule {
            visible: root.bench_columns
            readonly property bool more_before: root.first_day > 0
            readonly property bool more_after: root.first_day + root.fit_days < WeatherState.days.length
            label: root.window_days.length + " DAY · " + root.sub_names[Math.min(root.sub, root.sub_names.length - 1)].toUpperCase()
            note: more_before || more_after ? (more_before ? "◀ " : "") + "MORE" + (more_after ? " ▶" : "") : ""
        }

        Loader {
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: root.wttr_table
            visible: active
            sourceComponent: WttrTable {
                days: root.window_days
                first_day: root.first_day
                day_cursor: root.day_cursor
                scale_min: root.week_temp_range.min
                scale_max: root.week_temp_range.max
                sub: root.sub
                wind_max: root.wind_max
                on_select: root.on_select
            }
        }

        Loader {
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: root.hev_slots
            visible: active
            sourceComponent: WeaponSlots {
                days: root.window_days
                first_day: root.first_day
                day_cursor: root.day_cursor
                sub: root.sub
                on_select: root.on_select
            }
        }

        Loader {
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: root.materia_slots
            visible: active
            sourceComponent: MateriaSlots {
                sub: root.sub
                days: root.window_days
                first_day: root.first_day
                day_cursor: root.day_cursor
                on_select: root.on_select
            }
        }

        RowLayout {
            id: day_row
            visible: !root.row_replaced
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 4

            Repeater {
                model: root.window_days

                Item {
                    id: day_col
                    required property var modelData
                    required property int index
                    readonly property int day_index: root.first_day + day_col.index

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    Layout.fillHeight: true
                    transformOrigin: Item.Bottom
                    scale: root.mode7 && day_col.day_index !== root.day_cursor ? 0.93 : 1

                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                        }
                    }

                    Rectangle {
                        visible: root.mode7
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -5
                        width: parent.width * 0.8
                        height: 8
                        radius: 4
                        color: Qt.alpha(Style.pal.bg_shadow, 0.7)
                    }

                    Loader {
                        active: root.dq
                        anchors.fill: parent
                        anchors.margins: 0
                        sourceComponent: DqWindow {}
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -2
                        radius: Style.radius(4)
                        color: Style.range_line ? "transparent" : Style.selection_brackets.a > 0 || root.mission || root.mode7 ? Style.selection_bg : Style.pal.bg_surface
                        border.width: Style.range_line ? 1 : 0
                        border.color: Style.hairline_dim
                        visible: day_col.day_index === root.day_cursor && !root.custom_column && !root.dq

                        LockBrackets {}

                        Loader {
                            active: root.scan
                            anchors.fill: parent
                            sourceComponent: ScanLock {
                                shown: day_col.day_index === root.day_cursor && root.visible && Popups.open_name === "weather"
                            }
                        }

                        Rectangle {
                            visible: root.mission
                            width: parent.width
                            height: 2
                            color: Style.caret_color
                        }
                    }

                    Loader {
                        active: root.tower_columns
                        anchors.fill: parent
                        sourceComponent: TowerColumn {
                            day: day_col.modelData
                            selected: day_col.day_index === root.day_cursor
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                            labels_h: root.tower_labels_h
                            sub: root.sub
                            wind_max: root.wind_max
                        }
                    }

                    Loader {
                        active: root.camera
                        anchors.fill: parent
                        sourceComponent: CameraPhoto {
                            day: day_col.modelData
                            day_index: day_col.day_index
                            selected: day_col.day_index === root.day_cursor
                            scale_min: root.week_low
                            scale_max: root.week_high
                            sub: root.sub
                            wind_max: root.wind_max
                            slot_w: Math.floor((day_row.width - day_row.spacing * (root.window_days.length - 1)) / Math.max(1, root.window_days.length))
                        }
                    }

                    Loader {
                        active: root.dunes
                        anchors.fill: parent
                        sourceComponent: OasisDay {
                            day: day_col.modelData
                            selected: day_col.day_index === root.day_cursor
                            scale_min: root.window_temp_range.min
                            scale_max: root.window_temp_range.max
                            sub: root.sub
                            wind_max: root.wind_max
                            first: day_col.index === 0
                            last: day_col.index === root.window_days.length - 1
                            bleed: day_row.spacing / 2
                        }
                    }

                    Loader {
                        active: root.pill_columns
                        anchors.fill: parent
                        sourceComponent: DayColumn {
                            sub: root.sub
                            wind_max: root.wind_max
                            day: day_col.modelData
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                        }
                    }

                    Loader {
                        active: root.ws_panels
                        anchors.fill: parent
                        sourceComponent: WsDayPanel {
                            day: day_col.modelData
                            selected: day_col.day_index === root.day_cursor
                            sub: root.sub
                        }
                    }

                    Loader {
                        active: root.watch_columns
                        anchors.fill: parent
                        sourceComponent: WatchDayColumn {
                            day: day_col.modelData
                            day_index: day_col.day_index
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            col_w: day_col.width
                            sub: root.sub
                            wind_max: root.wind_max
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                        }
                    }

                    Loader {
                        active: root.lsp_columns
                        anchors.fill: parent
                        sourceComponent: LspDayColumn {
                            day: day_col.modelData
                            day_index: day_col.day_index
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            col_w: day_col.width
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                            sub: root.sub
                            wind_max: root.wind_max
                        }
                    }

                    Loader {
                        active: root.scan_columns
                        anchors.fill: parent
                        sourceComponent: ScanDayColumn {
                            day: day_col.modelData
                            day_index: day_col.day_index
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            col_w: day_col.width
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                            sub: root.sub
                            wind_max: root.wind_max
                        }
                    }

                    Loader {
                        active: root.battle_columns
                        anchors.fill: parent
                        sourceComponent: BattleDayColumn {
                            sub: root.sub
                            wind_max: root.wind_max
                            day: day_col.modelData
                            day_index: day_col.day_index
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            col_w: day_col.width
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                        }
                    }

                    Loader {
                        active: root.memcard_columns
                        anchors.fill: parent
                        sourceComponent: MemCardDayColumn {
                            sub: root.sub
                            wind_max: root.wind_max
                            day: day_col.modelData
                            day_index: day_col.day_index
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            col_w: day_col.width
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                        }
                    }

                    Loader {
                        active: root.mode7_columns
                        anchors.fill: parent
                        sourceComponent: Mode7DayColumn {
                            sub: root.sub
                            wind_max: root.wind_max
                            day: day_col.modelData
                            day_index: day_col.day_index
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            col_w: day_col.width
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                        }
                    }

                    Loader {
                        active: root.reticle_columns
                        anchors.fill: parent
                        sourceComponent: ReticleDayColumn {
                            sub: root.sub
                            wind_max: root.wind_max
                            day: day_col.modelData
                            day_index: day_col.day_index
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.day_cursor
                            col_w: day_col.width
                            scale_min: root.week_temp_range.min
                            scale_max: root.week_temp_range.max
                        }
                    }

                    Loader {
                        active: root.bench_columns
                        anchors.fill: parent
                        sourceComponent: BenchDayColumn {
                            sub: root.sub
                            wind_max: root.wind_max
                            day: day_col.modelData
                            label: root.day_label(day_col.modelData, day_col.day_index)
                            selected: day_col.day_index === root.bench_cursor
                            scale_min: root.week_low
                            scale_max: root.week_high
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.on_select(day_col.day_index)
                    }

                    DayBars {
                        visible: !root.custom_column
                        anchors.fill: parent
                        day: day_col.modelData
                        day_index: day_col.day_index
                        selected: day_col.day_index === root.day_cursor
                        sub: root.sub
                        label: root.day_label(day_col.modelData, day_col.day_index)
                        col_w: day_col.width
                        dq: root.dq
                        save_blocks: root.save_blocks
                        ladder: root.ladder
                        thin_range: root.thin_range
                        bar_area_h: root.bar_area_h
                        icon_size: root.icon_size
                        wind_max: root.wind_max
                        top_y: root.inner_top_y(day_col.modelData)
                        bottom_y: root.inner_bottom_y(day_col.modelData)
                    }
                }
            }
        }

        RowLayout {
            visible: root.camera && root.window_days.length > 0
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: ["HI LO °" + WeatherState.unit_symbol() + " · RAIN %", "WIND " + WeatherState.wind_unit().toUpperCase() + " · GUST · FROM", "UV INDEX 0-11 · BAND", "SUN HOURS · SHARE OF DAY"][root.sub]
                color: Style.pixel_shades[2]
                font.family: Style.font_family
                font.pixelSize: Style.fs(-5)
            }

            Text {
                visible: root.sub === 0
                text: Math.round(root.week_low) + "–" + Math.round(root.week_high) + "°" + WeatherState.unit_symbol()
                color: Style.pixel_shades[2]
                font.family: Style.font_family
                font.pixelSize: Style.fs(-5)
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.bench_columns
            visible: active
            sourceComponent: BenchDaySummary {
                day: WeatherState.days[root.bench_cursor] || null
            }
        }

        // Chevrons mark days outside the window; h/l scroll to them.
        RowLayout {
            visible: !root.bench_columns
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 4

            Text {
                opacity: root.first_day > 0 ? 1 : 0
                text: "‹"
                color: Style.pal.secondary
                font.family: Style.font_family
                font.pixelSize: Style.font_size
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                readonly property var selected: WeatherState.days[root.day_cursor]
                text: selected ? selected.cond + " · " + selected.precip.toFixed(2) + (WeatherState.metric ? " mm" : " in") + " · " + (WeatherState.fmt_hm(selected.sunrise) || "—") + "–" + (WeatherState.fmt_hm(selected.sunset) || "—") : ""
                color: Style.text_muted
                font.family: Style.font_family
                font.pixelSize: Style.fs(-3)
            }

            Text {
                opacity: root.first_day + root.fit_days < WeatherState.days.length ? 1 : 0
                text: "›"
                color: Style.pal.secondary
                font.family: Style.font_family
                font.pixelSize: Style.font_size
            }
        }
    }
}
