.pragma library

// Which of the five level icons (0 empty to 4 full) is nearest a charge of `percent`, one step per quarter.
function icon_step(percent) {
    return Math.max(0, Math.min(4, Math.round(percent / 25)));
}
