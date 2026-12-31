.pragma library

function crossedLowWarning(previousPercent, currentPercent, thresholdPercent) {
    return Number.isFinite(previousPercent)
        && Number.isFinite(currentPercent)
        && Number.isFinite(thresholdPercent)
        && thresholdPercent >= 0
        && currentPercent <= thresholdPercent
        && previousPercent > thresholdPercent;
}

// Level at or below which the equipment sleeps to protect data.
var criticalPercent = 3;

function validLevel(percent) {
    return Number.isFinite(percent) && percent >= 0;
}

// The one condition that lets the equipment sleep: a battery that is there, is
// discharging and has a readable level at or below the critical one. Asked when
// the 5 s start and again, on a live reading, when they end.
function criticalNow(reading) {
    return !!reading && reading.available === true && reading.onBattery === true
        && validLevel(reading.percent) && reading.percent <= criticalPercent;
}

// CortetsuPower.verify(): two busctl JSON lines, DisplayDevice's properties and
// UPower's OnBattery. Anything missing or mistyped is an unavailable reading.
function liveReading(text) {
    var none = { available: false, onBattery: false, percent: -1 };
    try {
        var lines = String(text).trim().split("\n");
        var device = JSON.parse(lines[0]).data[0];
        var onBattery = JSON.parse(lines[1]).data;
        var percent = device.Percentage.data;
        if (typeof onBattery !== "boolean" || typeof percent !== "number" || !validLevel(percent) || percent > 100
                || device.IsPresent.data !== true || device.Type.data !== 2)
            return none;
        return { available: true, onBattery: onBattery, percent: Math.round(percent) };
    } catch (error) {
        return none;
    }
}

// True when the critical notice and sleep must run now: a valid level at or
// below the critical one that has not been announced in this discharge. The
// caller has already checked that there is a battery and that it discharges.
function criticalDue(percent, noticeSent) {
    return validLevel(percent) && percent <= criticalPercent && !noticeSent;
}
