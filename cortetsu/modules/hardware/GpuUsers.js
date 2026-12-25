.pragma library

// What `cortetsu-hardware-probe --gpu-users` said, as the view's state and
// Spanish text. An answer that is not one is never "nobody uses it".

function parse(code, stdout) {
    let read = null;
    try {
        read = JSON.parse(stdout);
    } catch (e) {}
    if (code !== 0 || !read || typeof read !== "object" || !Array.isArray(read.users))
        return { state: "error", users: [] };
    if (!read.card)
        return { state: "absent", users: [] };
    return {
        state: "ready",
        asleep: read.status === "suspended" || read.status === "suspending",
        displays: Array.isArray(read.displays) ? read.displays.filter(name => typeof name === "string") : [],
        users: read.users.filter(user => Number.isInteger(user?.pid) && typeof user.name === "string")
    };
}

function joined(names) {
    return names.length < 2 ? names.join("") : `${names.slice(0, -1).join(", ")} y ${names[names.length - 1]}`;
}

// The reason, in one sentence.
function verdict(read) {
    if (read.state !== "ready")
        return "";
    if (read.asleep)
        return read.users.length === 0 ? qsTr("En reposo: nadie la usa.") : qsTr("En reposo, aunque estos programas la tienen abierta.");
    if (read.displays.length > 0)
        return qsTr("Despierta: dibuja %1. No puede dormir mientras siga conectado.").arg(joined(read.displays));
    return read.users.length === 0 ? qsTr("Despierta, sin ningún programa que la tenga abierta.") : qsTr("Despierta: la tienen abierta estos programas.");
}

function detail(user) {
    const mib = user.vram_mib;
    return [Number.isFinite(mib) ? (mib < 1024 ? `${mib} MiB` : `${(mib / 1024).toFixed(1)} GiB`) + " de VRAM" : "",
        `PID ${user.pid}`, user.mine ? "" : qsTr("De otro usuario")].filter(part => part).join(" · ");
}

function has(read, name) {
    return read.users.some(user => user.name.startsWith(name));
}

// What `--free-ollama` answered.
function freed(code, stdout) {
    let read = null;
    try {
        read = JSON.parse(stdout);
    } catch (e) {}
    if (read?.outcome === "ok" && Array.isArray(read.models))
        return qsTr("Ollama soltó %1").arg(joined(read.models));
    if (read?.outcome === "none")
        return qsTr("Ollama no tenía ningún modelo cargado");
    return qsTr("Ollama no respondió");
}
