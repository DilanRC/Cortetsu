.pragma library

// PMAN-03: what kill(1) actually did, from its exit code and its stderr
// (run with LC_ALL=C). A denied permission is not a process that ignores it.
function outcome(code, stderr) {
    if (code === 0)
        return "sent";
    const text = typeof stderr === "string" ? stderr : "";
    if (/Operation not permitted/.test(text))
        return "denied";
    if (/No such process/.test(text))
        return "gone";
    return "failed";
}
