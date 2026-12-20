.pragma library

// Each pair is [warning, critical]. They sit above what this class of laptop
// reaches under ordinary load, because an alert that fires on a normal day
// teaches the user to ignore the strip.
var limits = {
    cpuTempC: [90, 97],
    gpuTempC: [85, 92],
    memoryPct: [90, 96],
    diskPct: [90, 96],
    batteryPct: [20, 10]
};

function known(value) {
    return value !== null && value !== undefined && value !== "" && Number.isFinite(Number(value));
}

function rising(value, pair) {
    if (!known(value))
        return "";
    const number = Number(value);
    return number >= pair[1] ? "critical" : number >= pair[0] ? "warning" : "";
}

function falling(value, pair) {
    if (!known(value))
        return "";
    const number = Number(value);
    return number <= pair[1] ? "critical" : number <= pair[0] ? "warning" : "";
}

function hasReading(snapshot) {
    return !!snapshot && typeof snapshot === "object" && !!snapshot.cpu;
}

// F5 H-2: the answer of `cortetsu-hardware-probe --health`, or null when it is
// not one. The probe classifies (it knows the device's own limits); this file
// only turns its alerts into issues. Anything that is not the expected shape is
// null, never "no problems": a broken probe must not read as a healthy disk.
function parseProbe(stdout) {
    let parsed = null;
    try {
        parsed = typeof stdout === "string" ? JSON.parse(stdout.trim()) : null;
    } catch (error) {
        parsed = null;
    }
    if (!parsed || typeof parsed !== "object" || !Array.isArray(parsed.disks)
            || !parsed.units || !Array.isArray(parsed.units.system) || !Array.isArray(parsed.units.user))
        return null;
    const named = list => list.filter(u => u && typeof u.unit === "string" && u.unit !== "");
    return {
        disks: parsed.disks.filter(d => d && typeof d === "object" && Array.isArray(d.alerts)),
        units: { system: named(parsed.units.system), user: named(parsed.units.user), ignored: Number(parsed.units.ignored) || 0 },
        errors: parsed.errors && typeof parsed.errors === "object" ? parsed.errors : {}
    };
}

// Failed units of both scopes, system first.
function failedUnits(extra) {
    return extra && extra.units ? extra.units.system.concat(extra.units.user) : [];
}

// argv for "show the journal of this unit" (the caller puts the terminal in
// front). The probe only passes names in systemd's alphabet, and the name is
// checked again here so it can never be read as an option (no leading dash).
function logCommand(unit, scope) {
    const name = String(unit ?? "");
    if (!/^[A-Za-z0-9_:.@\\][A-Za-z0-9_:.@\\-]*$/.test(name))
        return [];
    return ["journalctl"].concat(scope === "user" ? ["--user"] : [], ["-e", "-u", name]);
}

function diskIssues(extra) {
    const issues = [];
    // Not Array.isArray: through a `var` property the list is a QML sequence.
    const disks = extra && extra.disks ? extra.disks : [];
    for (const disk of disks) {
        for (const alert of disk.alerts) {
            if (alert.severity !== "warning" && alert.severity !== "critical")
                continue;
            const flags = Array.isArray(alert.value) ? alert.value : [];
            issues.push({
                id: `disk-smart-${disk.id}-${alert.kind}`,
                kind: "disk-smart",
                sub: String(alert.kind),
                severity: alert.severity,
                value: flags.length > 0 ? flags.length : Number(alert.value),
                limit: alert.limit === null || alert.limit === undefined ? null : Number(alert.limit),
                flags: flags,
                target: "io",
                label: String(disk.model || disk.id || "")
            });
        }
    }
    return issues;
}

// What the probe could not vouch for, so the banner never says "all fine"
// about something it did not check. `status` is the probe's own ("" when the
// page does not use the probe at all). Each entry: { kind, label }.
//   disks         UDisks2 could not be read
//   units         systemctl failed for a scope
//   smart-stale   SmartUpdated is 0 or older than a week
//   smart-partial the live attributes (wear, media errors) could not be read
//   old           the last run failed; what is shown is the previous answer
function unchecked(extra, status) {
    if (status === undefined || status === null || status === "")
        return [];
    if (!extra)
        return [{ kind: "disks", label: "" }, { kind: "units", label: "" }];
    const out = [];
    const errors = extra.errors || {};
    if (status === "error")
        out.push({ kind: "old", label: "" });
    if (errors.disks)
        out.push({ kind: "disks", label: "" });
    if (errors.units_system || errors.units_user)
        out.push({ kind: "units", label: "" });
    // Indexed: through a `var` property the list is a QML sequence, and
    // for...of over it throws a type error.
    const disks = extra.disks || [];
    for (let index = 0; index < disks.length; ++index) {
        const disk = disks[index];
        const label = String(disk.model || disk.id || "");
        if (disk.smart_stale)
            out.push({ kind: "smart-stale", label: label });
        else if (disk.partial && !errors.disks)
            out.push({ kind: "smart-partial", label: label });
    }
    return out;
}

// Unix seconds of the newest SMART reading among the disks, or 0.
function smartTime(extra) {
    // Not Array.isArray: through a `var` property the list is a QML sequence.
    const disks = extra && extra.disks ? extra.disks : [];
    let newest = 0;
    for (let index = 0; index < disks.length; ++index) {
        const at = Number(disks[index].smart_updated);
        if (!disks[index].smart_stale && at > newest)
            newest = at;
    }
    return newest;
}

function unitIssue(extra) {
    const units = failedUnits(extra);
    if (units.length === 0)
        return [];
    return [{ id: "units", kind: "units", severity: "warning", value: units.length, target: "system", label: "", units: units }];
}

// Returns { level, issues }. `level` is "unknown" without a reading, otherwise
// "ok", "attention" or "critical". Each issue names the metric, its value and
// the page that explains it; the view owns the wording.
function evaluate(snapshot, extra) {
    if (!hasReading(snapshot))
        return { level: "unknown", issues: [] };

    const issues = [];
    const add = (id, kind, severity, value, target, label) => {
        if (severity)
            issues.push({ id: id, kind: kind, severity: severity, value: Number(value), target: target, label: label || "" });
    };

    add("cpu-temp", "cpu-temp", rising(snapshot.cpu.temp_c, limits.cpuTempC), snapshot.cpu.temp_c, "sensors");

    const gpus = snapshot.gpus || [];
    for (let index = 0; index < gpus.length; ++index) {
        const gpu = gpus[index] || {};
        add(`gpu-temp-${index}`, "gpu-temp", rising(gpu.temp_c, limits.gpuTempC), gpu.temp_c, "sensors", gpu.vendor);
    }

    const memory = snapshot.memory || {};
    add("memory", "memory", rising(memory.usage, limits.memoryPct), memory.usage, "processes");

    const disk = snapshot.disk || {};
    add("disk", "disk", rising(disk.usage, limits.diskPct), disk.usage, "io");

    const battery = snapshot.battery || {};
    if (battery.present && battery.status === "Discharging")
        add("battery", "battery", falling(battery.percent, limits.batteryPct), battery.percent, "power");

    for (const issue of diskIssues(extra).concat(unitIssue(extra)))
        issues.push(issue);

    issues.sort((a, b) => (a.severity === b.severity ? 0 : a.severity === "critical" ? -1 : 1));
    const level = issues.length === 0 ? "ok" : issues[0].severity === "critical" ? "critical" : "attention";
    return { level: level, issues: issues };
}
