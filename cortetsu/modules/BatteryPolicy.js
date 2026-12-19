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

// True when the critical notice and sleep must run now: a valid level at or
// below the critical one that has not been announced in this discharge. The
// caller has already checked that there is a battery and that it discharges.
function criticalDue(percent, noticeSent) {
    return validLevel(percent) && percent <= criticalPercent && !noticeSent;
}
