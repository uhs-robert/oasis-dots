.pragma library

// The sums behind Peak's calendar views: the month progress, the seven-day week of the cursor day, and where an event
// block and the NOW line sit on the hour timeline. Pure, so the node test can run it. Hours are floats from midnight
// in the displayed zone (the caller shifts the dates first).

const default_span_start = 9;
const default_span_hours = 6;

// { day, days, fraction } for a date: "DAY 9 OF 31" and how far along the month it is.
function month_progress(date) {
    const days = new Date(date.getFullYear(), date.getMonth() + 1, 0).getDate();
    const day = date.getDate();
    return { day: day, days: days, fraction: days > 0 ? day / days : 0 };
}

// The seven days of the week that holds `date`, from the week's first day (0 sunday, 1 monday).
function week_of(date, week_start) {
    const offset = (date.getDay() - week_start + 7) % 7;
    const days = [];
    for (let i = 0; i < 7; i++) days.push(new Date(date.getFullYear(), date.getMonth(), date.getDate() - offset + i));
    return days;
}

function hours_of(date) {
    return date.getHours() + date.getMinutes() / 60;
}

// Hours from the midnight that starts `day` to the wall time of `date`, clamped to 0-24. Both are shifted dates (their
// local getters read the shown zone). Counting in UTC calendar fields keeps a daylight-saving day from skewing it.
// An event that began on an earlier day clamps to 0 and one that ends on a later day to 24.
function hours_on_day(date, day) {
    const wall = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate(), date.getHours(), date.getMinutes());
    const midnight = Date.UTC(day.getFullYear(), day.getMonth(), day.getDate());
    return Math.max(0, Math.min(24, (wall - midnight) / 3600000));
}

// First hour of the timeline. It starts at 9 and moves to keep the NOW line an hour short of the end, so the next
// meeting shows, and then to include the day's first event when the NOW line still fits. Either may be -1 for none.
// At day level the chosen event (`chosen_start` to `chosen_end`, -1 for none) wins over both, so the lit block is
// always in view. Clamped so the span stays inside the day.
function span_start(first_hour, now_hour, hours, chosen_start, chosen_end) {
    const span = hours || default_span_hours;
    let start = default_span_start;
    if (now_hour >= 0 && now_hour >= start + span - 1) start = Math.floor(now_hour) - span + 2;
    if (first_hour >= 0 && first_hour < start) {
        const earlier = Math.floor(first_hour);
        if (now_hour < 0 || now_hour < earlier + span - 1) start = earlier;
    } else if (first_hour >= start + span && now_hour < 0) {
        start = Math.floor(first_hour);
    }
    if (chosen_start >= 0) {
        if (chosen_start < start) start = Math.floor(chosen_start);
        else if (chosen_end > start + span) start = Math.min(Math.floor(chosen_start), Math.ceil(chosen_end) - span);
    }
    return Math.max(0, Math.min(24 - span, start));
}

// The y and height of an event from `start_hour` to `end_hour` on a timeline `height` tall that shows `hours` hours
// from `first`. The block is clamped to the span and given at least `min_height`; null when it lies wholly outside.
function block_rect(start_hour, end_hour, first, hours, height, min_height) {
    const last = first + hours;
    if (end_hour <= first || start_hour >= last) return null;
    const per_hour = height / hours;
    const top = (Math.max(start_hour, first) - first) * per_hour;
    const bottom = (Math.min(end_hour, last) - first) * per_hour;
    const h = Math.max(min_height || 0, bottom - top);
    return { y: Math.min(top, Math.max(0, height - h)), h: h };
}

// y of the NOW line, or -1 when now is outside the span.
function now_y(now_hour, first, hours, height) {
    if (now_hour < first || now_hour >= first + hours) return -1;
    return (now_hour - first) / hours * height;
}

// Side-by-side lanes for events that overlap: [{ lane, lanes }] per event, in order, where `lanes` is how many lanes
// the event's cluster of overlapping events needs. `ranges` is [{ start, end }] sorted by start.
function lanes(ranges) {
    const out = [];
    let cluster = [];
    let cluster_end = -1;
    let ends = [];
    function close_cluster() {
        for (const i of cluster) out[i].lanes = ends.length;
        cluster = [];
        ends = [];
    }
    ranges.forEach((r, i) => {
        if (cluster.length > 0 && r.start >= cluster_end) close_cluster();
        let lane = ends.findIndex(end => end <= r.start);
        if (lane < 0) {
            lane = ends.length;
            ends.push(r.end);
        } else {
            ends[lane] = r.end;
        }
        cluster_end = cluster.length === 0 ? r.end : Math.max(cluster_end, r.end);
        out[i] = { lane: lane, lanes: 1 };
        cluster.push(i);
    });
    close_cluster();
    return out;
}

// First visible index of a list that shows `rows` of `total` and keeps `index` in view.
function window_start(index, total, rows) {
    return Math.max(0, Math.min(index - rows + 1, total - rows));
}

// "9:30" style hour label, 24-hour: "09:00".
function hour_label(hour) {
    return (hour < 10 ? "0" : "") + hour + ":00";
}
