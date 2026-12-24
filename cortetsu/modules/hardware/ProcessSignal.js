.pragma library

// PMAN-03, EXH0040-processes-02: what the probe's --signal actually did, from its exit code and
// its JSON line. A denied permission is not a process that ignores it, and a
// reused PID is reported as such, never signalled.
// "unavailable": the process needs the signal helper, which did not answer.
// "refused": INT to PID 1, which would reboot the machine.
const OUTCOMES = ["sent", "denied", "gone", "replaced", "unavailable", "refused"];

function outcome(code, stdout) {
    if (code !== 0 || typeof stdout !== "string")
        return "failed";
    let parsed;
    try {
        parsed = JSON.parse(stdout.trim());
    } catch (error) {
        return "failed";
    }
    const value = parsed && typeof parsed === "object" ? parsed.outcome : null;
    return OUTCOMES.indexOf(value) >= 0 ? value : "failed";
}
