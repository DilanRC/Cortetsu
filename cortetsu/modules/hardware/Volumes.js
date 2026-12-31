.pragma library

// F5 H-1: what the probe's --volumes and --volume said, as the view's state
// and Spanish text. The probe decides what a removable volume is; this file
// only reads its answer and never turns a failed or odd answer into data.

// { state: "ready" | "error", volumes: [...], error: "" } from the exit code
// and stdout of `cortetsu-hardware-probe --volumes`.
function parseList(code, stdout) {
    let parsed = null;
    try {
        parsed = typeof stdout === "string" ? JSON.parse(stdout.trim()) : null;
    } catch (error) {
        parsed = null;
    }
    if (code !== 0 || !parsed || typeof parsed !== "object" || !Array.isArray(parsed.volumes))
        return { state: "error", volumes: [], error: parsed && parsed.error ? String(parsed.error) : "" };
    return {
        state: "ready",
        volumes: parsed.volumes.filter(v => v && typeof v.device === "string" && v.device.startsWith("/dev/")),
        error: ""
    };
}

const OUTCOMES = ["ok", "denied", "busy", "already-mounted", "not-mounted", "unsupported",
    "unmounted", "unavailable", "not-removable", "replaced", "siblings-mounted", "lock-failed", "failed"];

// { outcome, mountpoint, detail, unmounted, blocked } from the exit code and stdout of `--volume`.
function parseAction(code, stdout) {
    let parsed = null;
    try {
        parsed = typeof stdout === "string" ? JSON.parse(stdout.trim()) : null;
    } catch (error) {
        parsed = null;
    }
    const outcome = parsed && typeof parsed === "object" ? parsed.outcome : null;
    if (code !== 0 || OUTCOMES.indexOf(outcome) < 0)
        return { outcome: "failed", mountpoint: "", detail: "", unmounted: [], blocked: "" };
    return {
        outcome,
        mountpoint: String(parsed.mountpoint ?? ""),
        detail: String(parsed.detail ?? ""),
        // Devices an eject had already unmounted, and the one it stopped at.
        unmounted: Array.isArray(parsed.unmounted) ? parsed.unmounted.map(String) : [],
        blocked: String(parsed.blocked ?? "")
    };
}

// The sentence for the status line. `title` names the volume.
function message(action, outcome, title, mountpoint, detail) {
    const mount = action === "mount";
    const eject = action === "eject";
    switch (outcome) {
    case "ok":
        return mount
            ? (mountpoint ? qsTr("%1 montado en %2").arg(title).arg(mountpoint) : qsTr("%1 montado").arg(title))
            : eject ? qsTr("%1 expulsado: ya puedes retirarlo").arg(title) : qsTr("%1 desmontado").arg(title);
    case "unmounted":
        return qsTr("%1 desmontado: ya puedes retirarlo, aunque el dispositivo no se apaga por software").arg(title);
    case "busy":
        return qsTr("%1 está en uso. Cierra los programas que lo usan e inténtalo de nuevo").arg(title);
    case "denied":
        return qsTr("El sistema no autorizó la operación sobre %1").arg(title);
    case "already-mounted":
        return qsTr("%1 ya estaba montado").arg(title);
    case "not-mounted":
        return qsTr("%1 ya estaba desmontado").arg(title);
    case "unsupported":
        return qsTr("%1 no admite esta operación").arg(title);
    case "unavailable":
        return qsTr("Falta udisksctl: instala udisks2 para montar y expulsar");
    case "siblings-mounted":
        return qsTr("Desmonta las otras ranuras primero (%1): apagar el lector las apagaría todas").arg(detail || "");
    case "lock-failed":
        return qsTr("No se pudo cerrar el volumen cifrado de %1; la unidad no se apagó").arg(title);
    case "replaced":
        return qsTr("Ahora hay otra unidad en el lugar de %1; no se hizo nada").arg(title);
    case "not-removable":
        return qsTr("%1 ya no está conectado como unidad extraíble; no se hizo nada").arg(title);
    default:
        return qsTr("No se pudo completar la operación sobre %1").arg(title);
    }
}

// A stopped eject says what it already did: "A desmontado; B sigue en uso".
// `unmounted` and `blocked` are device paths; `titleOf` names one.
function partial(unmounted, blocked, titleOf, outcome) {
    // Which one of several is in use, also when it was the first.
    if (!unmounted || unmounted.length === 0)
        return outcome === "busy" && blocked ? qsTr("Lo que está en uso es %1").arg(titleOf(blocked)) : "";
    const done = unmounted.map(titleOf).join(", ");
    const rest = blocked ? titleOf(blocked) : "";
    if (outcome === "busy" && rest)
        return qsTr("%1 desmontado; %2 sigue en uso").arg(done).arg(rest);
    return rest ? qsTr("%1 desmontado; %2 no se pudo cerrar").arg(done).arg(rest)
        : qsTr("%1 desmontado; la unidad no se apagó").arg(done);
}

function icon(volume) {
    return volume?.encrypted ? "lock" : volume?.kind === "card" ? "sd_card" : volume?.kind === "usb" ? "usb" : "hard_drive";
}

// "exFAT · 59.6 GiB · /run/media/u/FOTOS", or "… · Sin montar".
function detail(volume, formatBytes) {
    const parts = [String(volume?.fstype ?? ""), formatBytes(volume?.size_bytes)];
    parts.push(volume?.mounted ? String(volume.mountpoint) : qsTr("Sin montar"));
    if (volume?.read_only)
        parts.push(qsTr("solo lectura"));
    if (volume?.encrypted)
        parts.push(qsTr("cifrado"));
    return parts.filter(p => !!p).join(" · ");
}

function indexOf(volumes, device) {
    for (let i = 0; i < volumes.length; ++i) {
        if (volumes[i].device === device)
            return i;
    }
    return -1;
}
