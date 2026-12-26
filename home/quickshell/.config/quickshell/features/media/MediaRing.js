.pragma library

// Pointer math for the seek ring (VisorDisc.qml). (dx, dy) is the pointer from the ring's centre, y down.

// The place round the ring as a fraction, 0 at 12 o'clock and running clockwise, below 1.
function ratio_at(dx, dy) {
    const turn = Math.atan2(dx, -dy) / (2 * Math.PI);
    return turn < 0 ? turn + 1 : turn;
}

function on_ring(dx, dy, inner, outer) {
    const r = Math.hypot(dx, dy);
    return r >= inner && r <= outer;
}

// What a press does with `current`, the ratio the knob shows, on a ring of radius `radius`. A press within `reach` of
// the knob picks it up where it is and seeks nothing: the knob straddles 12 o'clock at both ends, so reading the pointer
// there would jump from one end of the track to the other. Anywhere else seeks to the pointer.
function press(dx, dy, current, radius, reach) {
    const turn = current * 2 * Math.PI;
    if (Math.hypot(dx - radius * Math.sin(turn), dy + radius * Math.cos(turn)) <= reach) return { position: current, seek: false };
    return { position: ratio_at(dx, dy), seek: true };
}

// A drag's position after the pointer moves from ratio `from` to `to`, taking the shorter way round. It is not clamped:
// a drag past 12 o'clock has to stay at that end until the pointer comes back, not jump to the other one.
function drag(position, from, to) {
    let step = to - from;
    if (step > 0.5) step -= 1;
    else if (step < -0.5) step += 1;
    return position + step;
}
