.pragma library
// Texts of «Diagnóstico de Cortetsu». Pure: the reading comes from
// `cortetsu-hardware-probe --self` and the counts from the services.

function mib(kib) {
    return Number.isFinite(kib) ? `${(kib / 1024).toLocaleString(Qt.locale("es_CR"), "f", 0)} MiB` : "";
}

function bytes(value) {
    return Number.isFinite(value) ? mib(value / 1024) : "";
}

function share(value) {
    return value && Number.isFinite(value.avg10) ? `${value.avg10.toFixed(1)} % en 10 s · ${value.avg60.toFixed(1)} % en 1 min` : "";
}

var cacheNames = { cortetsu: "Caché de Cortetsu", qml: "QML compilado", shaders: "Shaders de Qt" };

// `services`: [{ name, consumers }]; `latency`: { count, average, max } in ms.
function rows(reading, services, latency) {
    const out = [];
    const add = (group, label, value, note) => out.push({ group: group, label: label, value: value, note: note || "" });
    if (!reading || reading.error)
        return out;
    add("Memoria", "Shell y ayudantes", mib(reading.pss_kib),
        "PSS: la memoria compartida se reparte entre quienes la usan. No se puede atribuir a cada módulo.");
    add("Memoria", "Solo el shell", mib(reading.shell_pss_kib));
    if (reading.swap_kib > 0)
        add("Memoria", "En swap", mib(reading.swap_kib));
    if (reading.unread > 0)
        add("Memoria", "Procesos sin lectura", String(reading.unread), "Terminaron mientras se leían o son de otro usuario.");
    for (const item of reading.processes ?? [])
        add("Procesos", item.count > 1 ? `${item.name} × ${item.count}` : item.name, mib(item.pss_kib));
    const active = (services ?? []).filter(item => item.consumers !== 0);
    for (const item of active)
        add("Lecturas en marcha", item.name, item.consumers === 1 ? "1 vista" : `${item.consumers} vistas`);
    if (active.length === 0)
        add("Lecturas en marcha", "Ninguna", "Nadie las mira");
    for (const item of reading.caches ?? [])
        add("Cachés", cacheNames[item.id] ?? item.id, (reading.caches_complete === false ? "más de " : "") + bytes(item.bytes));
    if (latency && latency.count > 0)
        add("Respuesta de Hyprland", "Lista de ventanas", `${latency.average} ms de media · ${latency.max} ms la peor`, `${latency.count} consultas desde que se abrió el shell`);
    for (const [key, label] of [["memory", "Memoria"], ["cpu", "Procesador"], ["io", "Disco"]])
        add("Presión del equipo", label, share(reading.pressure?.[key]),
            "Parte del tiempo en que algo esperó por falta de este recurso. Es de todo el equipo, no solo de Cortetsu.");
    if (reading.last_problem)
        add("Último aviso del registro", reading.last_problem.at, reading.last_problem.text);
    return out;
}

// What is copied is what is on screen, nothing more.
function report(rows) {
    let group = "";
    const lines = ["Diagnóstico de Cortetsu"];
    for (const row of rows) {
        if (row.group !== group) {
            group = row.group;
            lines.push("", group);
        }
        lines.push(`  ${row.label}: ${row.value || "No disponible"}`);
    }
    return lines.join("\n");
}
