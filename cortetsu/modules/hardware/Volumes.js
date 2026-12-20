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
    "unmounted", "unavailable", "not-removable", "failed"];

// { outcome, mountpoint, detail } from the exit code and stdout of `--volume`.
function parseAction(code, stdout) {
    let parsed = null;
    try {
        parsed = typeof stdout === "string" ? JSON.parse(stdout.trim()) : null;
    } catch (error) {
        parsed = null;
    }
    const outcome = parsed && typeof parsed === "object" ? parsed.outcome : null;
    if (code !== 0 || OUTCOMES.indexOf(outcome) < 0)
        return { outcome: "failed", mountpoint: "", detail: "" };
    return { outcome, mountpoint: String(parsed.mountpoint ?? ""), detail: String(parsed.detail ?? "") };
}

// The sentence for the status line. `title` names the volume.
function message(action, outcome, title, mountpoint) {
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
    case "not-removable":
        return qsTr("%1 ya no está conectado como unidad extraíble; no se hizo nada").arg(title);
    default:
        return qsTr("No se pudo completar la operación sobre %1").arg(title);
    }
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
