.pragma library

// Seconds as m:ss.
function clock(seconds) {
    var s = Math.max(0, Math.floor(seconds) || 0);
    return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
}
