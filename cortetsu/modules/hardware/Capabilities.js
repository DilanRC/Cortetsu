.pragma library

// What `cortetsu-hardware-probe --capabilities` said, as rows: the state in
// words and the next step of what is missing. "unknown" is not "no hay".
function names() {
    return {
        "power-profiles": qsTr("Perfiles de energía"), battery: qsTr("Batería"), volumes: qsTr("Unidades extraíbles"),
        network: qsTr("Red"), bluetooth: qsTr("Bluetooth"), "game-mode": qsTr("Modo juego"),
        "external-brightness": qsTr("Brillo de monitores externos"), nvidia: qsTr("Gráfica NVIDIA")
    };
}

function packages(id) {
    return ({ "power-profiles": "power-profiles-daemon", battery: "upower", volumes: "udisks2", network: "networkmanager",
        bluetooth: "bluez", "game-mode": "gamemode", "external-brightness": "ddcutil", nvidia: "nvidia-utils" })[id] || "";
}

function stateText(state) {
    return ({ ready: qsTr("Disponible"), "on-demand": qsTr("Arranca al usarlo"), asleep: qsTr("En reposo"),
        stopped: qsTr("Sin servicio"), denied: qsTr("Sin permiso"), absent: qsTr("No instalado") })[state] || qsTr("Sin comprobar");
}

function step(row) {
    switch (row.state) {
    case "stopped":
        return row.id === "external-brightness" ? qsTr("Falta el módulo i2c-dev: sudo modprobe i2c-dev")
            : row.id === "nvidia" ? qsTr("La tarjeta está, y falta nvidia-smi: instala nvidia-utils")
            : qsTr("Está instalado y nadie responde: systemctl %1enable --now %2").arg(row.user_unit ? "--user " : "").arg(row.unit);
    case "denied":
        return row.id === "external-brightness" ? qsTr("Tu usuario no puede abrir /dev/i2c-*: añádelo al grupo i2c y vuelve a entrar")
            : qsTr("El servicio responde y polkit no autoriza %1 en esta sesión").arg(row.action);
    case "absent":
        return row.id === "nvidia" ? qsTr("Este equipo no tiene ninguna") : qsTr("Opcional: paquete %1").arg(packages(row.id));
    case "asleep":
        return qsTr("No se le pregunta nada para no despertarla");
    case "ready":
    case "on-demand":
        return "";
    default:
        return qsTr("El sistema no respondió. Vuelve a comprobarlo");
    }
}

function parse(code, text) {
    let read = null;
    try {
        read = JSON.parse(text);
    } catch (e) {}
    if (code !== 0 || !read || !Array.isArray(read.capabilities))
        return { state: "error", rows: [], time: 0 };
    const known = names();
    return {
        state: "ready", time: Number(read.time) * 1000 || 0,
        rows: read.capabilities.filter(row => row && known[row.id]).map(row => ({
            id: row.id, name: known[row.id], state: row.state, stateText: stateText(row.state), step: step(row),
            source: row.interface || row.program || "", attention: row.state === "stopped" || row.state === "denied"
        }))
    };
}
