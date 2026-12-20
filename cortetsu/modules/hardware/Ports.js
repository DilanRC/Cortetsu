.pragma library

// F5 H-3: what the probe's --ports said, as the view's state and Spanish
// text. The probe reads /proc/net and names the owners it is allowed to see;
// this file only reads its answer and never turns a failed answer into an
// empty list.

// { state: "ready" | "error", ports: [...], truncated, error } from the exit
// code and stdout of `cortetsu-hardware-probe --ports`.
function parseList(code, stdout) {
    let parsed = null;
    try {
        parsed = typeof stdout === "string" ? JSON.parse(stdout.trim()) : null;
    } catch (error) {
        parsed = null;
    }
    if (code !== 0 || !parsed || typeof parsed !== "object" || !Array.isArray(parsed.ports))
        return { state: "error", ports: [], truncated: false, error: parsed && parsed.error ? String(parsed.error) : "" };
    return {
        state: "ready",
        ports: parsed.ports.filter(p => p && typeof p.endpoint === "string" && p.endpoint !== ""
            && (p.proto === "tcp" || p.proto === "udp")),
        truncated: parsed.truncated === true,
        error: ""
    };
}

// What names a row across refreshes: the endpoint, who holds it and which uid.
function key(port) {
    return port ? `${port.proto}|${port.endpoint}|${port.pid ?? ""}|${port.uid ?? ""}` : "";
}

function indexOf(ports, wanted) {
    return wanted === "" ? -1 : ports.findIndex(p => key(p) === wanted);
}

// Reachable from other machines (all interfaces or one external address).
function exposed(port) {
    return !!port && port.scope !== "loopback";
}

function exposedCount(ports) {
    return ports.filter(exposed).length;
}

// Only your own processes can be opened in the Procesos page.
function canJump(port) {
    return !!port && port.owner === "self" && Number(port.pid) > 1;
}

function scopeText(port) {
    switch (port?.scope) {
    case "all":
        return qsTr("Todas las interfaces");
    case "loopback":
        return qsTr("Solo este equipo");
    default:
        return qsTr("Solo %1").arg(port?.address ?? "");
    }
}

function ownerText(port) {
    switch (port?.owner) {
    case "self":
        return port.process ? `${port.process} (${port.pid})` : qsTr("PID %1").arg(port.pid);
    case "unknown":
        return qsTr("Proceso tuyo no localizado");
    case "system":
        return qsTr("Sistema (sin permiso para ver el proceso)");
    default:
        return qsTr("Otro usuario (sin permiso para ver el proceso)");
    }
}

function protoText(port) {
    return port?.proto === "udp" ? "UDP" : "TCP";
}

// Second line of a row: protocol, reach, owner.
function detail(port) {
    return [protoText(port), scopeText(port), ownerText(port)].join(" · ");
}

// Title of a row: the endpoint, then the well-known service when /etc/services has one.
function title(port) {
    return port?.service ? `${port.endpoint} · ${port.service}` : (port?.endpoint ?? "");
}

// The text a copy puts on the clipboard: only "address:port".
function copyText(port) {
    return port?.endpoint ?? "";
}

function summary(ports) {
    if (ports.length === 0)
        return "";
    const open = exposedCount(ports);
    return open > 0 ? qsTr("%1 en escucha · %2 expuestos").arg(ports.length).arg(open)
                    : qsTr("%1 en escucha · ninguno expuesto").arg(ports.length);
}
