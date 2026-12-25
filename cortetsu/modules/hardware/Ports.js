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
    if (port?.container)
        return qsTr("Contenedor %1").arg(port.container.name);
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

// The project behind the port, unless the container's name already says it.
function projectText(port) {
    const name = port?.project?.name ?? "";
    return name && !(port.container?.name ?? "").startsWith(name) ? qsTr("Proyecto %1").arg(name) : "";
}

// Second line of a row: protocol, owner, project and reach.
function detail(port) {
    return [protoText(port), ownerText(port), projectText(port), scopeText(port)].filter(part => part !== "").join(" · ");
}

// The page behind a TCP port, or "" for what a browser cannot open. "Every
// interface" is not an address to visit: this machine answers it as localhost.
function webAddress(port) {
    if (port?.proto !== "tcp")
        return "";
    const host = port.scope === "all" || port.address === "127.0.0.1" ? "localhost"
        : port.family === "ipv6" ? `[${port.address}]` : port.address;
    return `http://${host}:${port.port}`;
}

function canStop(port) {
    return !!port?.container?.id;
}

// What the probe's --container answered, as the panel says it.
function stopMessage(code, stdout, name) {
    let result = null;
    try {
        result = JSON.parse(stdout);
    } catch (error) {
        result = null;
    }
    switch (code === 0 ? result?.outcome : "") {
    case "ok":
        return qsTr("%1 está parado").arg(name);
    case "gone":
        return qsTr("%1 ya no estaba en marcha").arg(name);
    case "denied":
        return qsTr("Docker no te deja parar %1").arg(name);
    default:
        return [qsTr("No se pudo parar %1").arg(name), result?.detail ?? ""].filter(part => part !== "").join(": ");
    }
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
