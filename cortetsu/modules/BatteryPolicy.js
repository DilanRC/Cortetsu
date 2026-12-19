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

// True when the critical notice and sleep must run now: discharging at the
// critical level, and not already announced in this discharge.
function criticalDue(percent, onBattery, hasBattery, noticeSent) {
    return hasBattery === true
        && onBattery === true
        && validLevel(percent)
        && percent <= criticalPercent
        && !noticeSent;
}

// True when a resume must clear the "already announced" flag: the equipment
// woke still critical on battery. A sleep still pending coalesces repeated
// resume signals into one notice.
function rearmOnResume(percent, onBattery, hasBattery, sleepPending) {
    return !sleepPending
        && hasBattery === true
        && onBattery === true
        && validLevel(percent)
        && percent <= criticalPercent;
}
