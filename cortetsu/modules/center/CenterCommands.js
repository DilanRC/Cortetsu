.pragma library
.import "CenterNav.js" as Nav

// What the search can do, besides where it can go. Pure. `args` go to the plan
// dialog, which says what will happen before anything does; `ref` is a place.
// Those of a section that is off are not offered.
const commands = Object.freeze([
    { section: "tailscale", title: "Conectar Tailscale", icon: "link", keywords: "activar vpn red encender", args: ["tailscale", "connect"] },
    { section: "tailscale", title: "Desconectar Tailscale", icon: "link_off", keywords: "apagar vpn red", args: ["tailscale", "disconnect"] },
    { section: "warp", title: "Conectar WARP", icon: "link", keywords: "activar vpn cloudflare encender", args: ["warp", "connect"] },
    { section: "warp", title: "Desconectar WARP", icon: "link_off", keywords: "apagar vpn cloudflare", args: ["warp", "disconnect"] },
    { section: "calendar", title: "Crear un evento", icon: "event", keywords: "nuevo añadir calendario cita", ref: { section: "calendar", create: true } },
    { section: "tasks", title: "Crear una tarea", icon: "add_task", keywords: "nueva añadir pendiente", ref: { section: "tasks", create: true } },
    { section: "github", title: "Ver lo que me espera en GitHub", icon: "code", keywords: "avisos notificaciones revisiones rojo fallos pr", ref: { section: "github", view: "waiting" } },
    { section: "aur", title: "Ver las actualizaciones", icon: "update", keywords: "actualizar paquetes sistema riesgo", ref: { section: "aur", tab: "updates" } },
    { section: "sync", title: "Exportar la configuración", icon: "upload_file", keywords: "copia guardar sincronizar", ref: { section: "sync" } }
].map(entry => Object.freeze(entry)));

function all() { return commands; }

// `on` says whether a section is on.
function matching(query, on) {
    const words = Nav.plain(query).split(/\s+/).filter(word => word);
    if (words.length === 0 || words.join("").length < 2) return [];
    return commands.filter(entry => {
        const text = Nav.plain(`${entry.title} ${entry.keywords}`).split(/[^a-z0-9]+/);
        return on(entry.section) && words.every(word => text.some(part => part.startsWith(word)));
    });
}
