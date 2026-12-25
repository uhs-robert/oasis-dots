.pragma library

// The sums behind the day timeline. Pure, so the node test can run them.

// Timeline hours are wall-clock hours of the shown day, 0-24, so a DST change never slides an event off its label.
function clock_hours(ms) {
    const d = new Date(ms);
    return d.getHours() + d.getMinutes() / 60;
}

// A timed event cut to `day` (a Date inside it): one that runs over a midnight stops at the day's edge.
function day_span(start_ms, end_ms, day) {
    const first = new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime();
    const next = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1).getTime();
    const s = start_ms < first ? 0 : clock_hours(start_ms);
    const en = end_ms >= next ? 24 : clock_hours(end_ms);
    return {
        s: s,
        en: Math.max(s, en),
        from_before: start_ms < first,
        to_after: end_ms > next,
        // Nothing left to place on an hour scale: it belongs in the all-day strip.
        whole_day: start_ms <= first && end_ms >= next
    };
}

// Working hours, stretched to the starts and ends that fall on the day. A cut edge does not stretch them to midnight:
// an event from an earlier day only asks for the hour before its end, one running on for the hour after its start,
// and it runs off the rail's edge.
function rail_hours(spans) {
    let first = 8, last = 18;
    for (const p of spans) {
        first = Math.min(first, Math.floor(p.from_before ? Math.max(0, p.en - 1) : p.s));
        last = Math.max(last, Math.ceil(Math.min(24, p.to_after ? p.s + 1 : Math.max(p.en, p.s + 0.25))));
    }
    return { first: first, last: last };
}

// Lays spans (sorted by start) on the rail. `min_hours` is the height the shortest block is drawn at, so two that
// would touch on screen count as overlapping; but before an event that starts once this one is over, a block gives up
// height down to `floor_hours` rather than share the width with it. Overlapping events share the width: each takes the first lane free at
// its start, and a run of them is as many lanes wide as its busiest moment. A first-lane event keeps the full width
// (`wide`) when everything over it starts at least `title_hours` later; those then sit on its right part. `clear`
// is how many hours from its top no later block covers, `span` how many lanes it fills: its own and those to its
// right that nothing takes while it lasts.
function place(spans, rail, min_hours, title_hours, floor_hours = min_hours) {
    const out = [];
    let run = [], lanes = [], run_end = -1;
    const flush = () => {
        for (const p of run) {
            p.lanes = lanes.length;
            const over = run.filter(q => q.lane > p.lane && q.s < p.en && q.en > p.s);
            const gap = over.length ? Math.min(...over.map(q => q.s)) - p.s : 0;
            p.wide = p.lane === 0 && over.length > 0 && gap >= title_hours;
            p.clear = p.wide ? gap : p.en - p.s;
            p.span = 1;
            while (p.lane + p.span < p.lanes && !run.some(q => q.lane === p.lane + p.span && q.s < p.en && q.en > p.s)) p.span++;
        }
        out.push(...run);
        run = [];
        lanes = [];
        run_end = -1;
    };
    for (const span of spans) {
        const s = Math.max(rail.first, Math.min(span.s, rail.last - min_hours));
        let en = Math.max(s + min_hours, Math.min(span.en, rail.last));
        const next = spans.find(q => q.s >= span.en && q.s > s);
        if (next && next.s >= s + floor_hours) en = Math.min(en, next.s);
        if (run.length && s >= run_end) flush();
        let lane = lanes.findIndex(end => end <= s);
        if (lane < 0) lane = lanes.length;
        lanes[lane] = en;
        run.push({ i: span.i, s: s, en: en, lane: lane, lanes: 1, span: 1, wide: false, clear: 0 });
        run_end = Math.max(run_end, en);
    }
    flush();
    return out;
}

// "59m" under an hour, then hours and padded minutes ("1h 01m", "5h 27m").
function wait_text(total) {
    if (total < 60) return total + "m";
    const m = total % 60;
    return Math.floor(total / 60) + "h " + (m < 10 ? "0" : "") + m + "m";
}
