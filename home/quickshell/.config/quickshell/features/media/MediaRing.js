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

// A drag's position after the pointer moves from ratio `from` to `to`, taking the shorter way round. It is not clamped:
// a drag past 12 o'clock has to stay at that end until the pointer comes back, not jump to the other one.
function drag(position, from, to) {
    let step = to - from;
    if (step > 0.5) step -= 1;
    else if (step < -0.5) step += 1;
    return position + step;
}
