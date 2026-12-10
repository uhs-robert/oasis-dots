import Quickshell.Io
import qs.features.popups

IpcHandler {
    target: "calendar"

    // Rereads the cache now, for calendar-sync to call after it writes.
    function refresh(): void {
        CalendarState.refresh();
    }

    // Opens the clock popup on a day, "YYYY-MM-DD".
    function open_day(date: string): string {
        if (!CalendarState.parse_day(date)) return "bad date, expected YYYY-MM-DD";
        CalendarState.requested_day = date;
        Popups.open("clock", undefined);
        return "ok";
    }

    // TEMP(calendar-compare): `calendar layout b|c` picks the peak calendar layout, for the owner test and shadow shots.
    function layout(name: string): string { // TEMP(calendar-compare)
        if (name !== "b" && name !== "c") return "bad layout, expected b or c"; // TEMP(calendar-compare)
        CalendarState.peak_variant = name; // TEMP(calendar-compare)
        return "ok"; // TEMP(calendar-compare)
    } // TEMP(calendar-compare)
}
