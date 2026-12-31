pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"
import "../modules/ScreenPrefs.js" as ScreenPrefs
import "../modules/desktop/SceneModel.js" as SceneModel
import "../utils"
import "StoredFile.js" as Stored

// The one owner of the scene library ($XDG_CONFIG_HOME/cortetsu/scenes.json)
// and of the scene on trial. A trial lives in memory: DesktopWidgets.preview
// and CortetsuConfig.screenPreview. Confirming writes the preferences once and
// is one step back; closing the shell before that leaves them as they were.
//
// Scenes only place widgets and the Hub's islands. Resolution, scale and
// refresh rate belong to DisplayTransaction, with its own countdown.
Singleton {
    id: root

    property var library: SceneModel.emptyLibrary()
    // The library on disk; `library` may hold a change that is not there yet.
    property var confirmed: library
    readonly property bool pending: JSON.stringify(library) !== JSON.stringify(confirmed)
    // The same words as CortetsuRules: only "ok" and "failed" can be changed.
    property string state: "loading"
    property string error: ""
    property int omitted: 0
    property int adjusted: 0
    readonly property var scenes: library.scenes
    readonly property bool writable: Stored.WRITABLE.includes(state)
    readonly property bool full: scenes.length >= SceneModel.MAX_SCENES

    // The scene on trial and what it would change (SceneModel.plan).
    property var plan: null
    property var choice: ({})
    readonly property bool previewing: plan !== null
    readonly property var trial: previewing ? find(plan.id) : null
    // The topology the plan was made for: another one makes it void.
    property string plannedFor: ""
    readonly property string topology: JSON.stringify(outputs.map(o => [o.name, o.key, o.width, o.height, o.reserved]))
    // One step back: { items: [before, after], hub: { name: [before, after] }, label }.
    property var lastApplied: null
    readonly property bool canUndo: lastApplied !== null && !previewing
    // A monitor the applied scene was missing came back: { id, label, roles }.
    // A scene that a rule or a project proposes; the user places it.
    property string suggested: ""
    function suggest(id: string): bool {
        if (!find(id))
            return false;
        suggested = id;
        return true;
    }
    readonly property var offer: {
        if (previewing)
            return null;
        if (find(suggested))
            return { id: suggested, label: find(suggested).label, roles: [] };
        const applied = library.local.applied;
        const scene = find(applied.id);
        if (!scene || applied.missing.length === 0)
            return null;
        const found = SceneModel.resolveRoles(scene.outputs.map(o => o.role), outputs, library.local.roles, null);
        const back = applied.missing.filter(role => !found.missing.includes(role));
        return back.length > 0 ? { id: scene.id, label: scene.label, roles: back } : null;
    }
    onOfferChanged: if (offer) CortetsuToaster.toast(offer.roles.length > 0 ? qsTr("Volvió una pantalla de «%1»").arg(offer.label) : qsTr("Escena «%1» lista").arg(offer.label), qsTr("Ajustes → Widgets → Escenas la coloca como estaba"), "desktop_windows")

    readonly property var outputs: Quickshell.screens.map(screen => ({
        name: screen.name, key: ScreenPrefs.keyFor(screen), model: screen.model,
        x: screen.x, y: screen.y, width: screen.width, height: screen.height,
        reserved: DesktopWidgets.reservedFor(screen.name),
        hub: { order: CortetsuConfig.forScreen(screen, "bottomHub.order").split(","), hidden: CortetsuConfig.forScreen(screen, "bottomHub.hidden").split(",").filter(Boolean) }
    }))

    function find(id: string): var { return scenes.find(scene => scene.id === id) ?? null; }

    function roleLabel(role: string): string {
        return role === "internal" ? qsTr("pantalla del portátil") : role === "external-1" ? qsTr("segunda pantalla") : qsTr("pantalla externa %1").arg(role.split("-")[1]);
    }

    // --- Library ------------------------------------------------------------

    function store(next: var): bool {
        if (!writable) {
            error = error || qsTr("La biblioteca todavía se está leyendo");
            return false;
        }
        error = "";
        library = next;
        file.write(stringify(next));
        return true;
    }
    function stringify(value: var): string { return JSON.stringify(value, null, 2) + "\n"; }
    function retry(): void { if (pending) store(library); }
    function discard(): void { if (writable) { library = confirmed; state = "ok"; error = ""; } }
    function withScenes(list: var, local = library.local): var {
        return { schema: SceneModel.SCHEMA, scenes: list, local: local };
    }

    // Saves what is on the desktop now. With an id, over that scene: monitors
    // not connected keep what the scene had for them.
    function save(label: string, id = ""): string {
        const was = find(id);
        const scene = SceneModel.capture(was ? was.label : label, was ? was.id : SceneModel.newId(), CortetsuConfig.themeId, outputs, DesktopWidgets.items, library.local.roles);
        if (!scene || (!was && full))
            return "";
        const roles = Object.assign({}, library.local.roles);
        const named = SceneModel.rolesFor(outputs, library.local.roles);
        for (const output of outputs) {
            if (named[output.name] && outputs.filter(o => o.key === output.key).length === 1)
                roles[named[output.name]] = output.key;
        }
        if (was)
            scene.outputs = scene.outputs.concat(was.outputs.filter(o => !scene.outputs.some(x => x.role === o.role)));
        const local = Object.assign({}, library.local, { roles });
        return store(withScenes(was ? scenes.map(s => s.id === id ? scene : s) : scenes.concat([scene]), local)) ? scene.id : "";
    }
    function rename(id: string, label: string): bool {
        const clean = SceneModel.cleanLabel(label);
        return !!clean && !!find(id) && store(withScenes(scenes.map(s => s.id === id ? Object.assign({}, s, { label: clean }) : s)));
    }
    function duplicate(id: string): string {
        const scene = find(id);
        if (!scene || full)
            return "";
        const copy = Object.assign({}, scene, { id: SceneModel.newId(), label: SceneModel.cleanLabel(qsTr("%1 (copia)").arg(scene.label.slice(0, 50))) });
        return store(withScenes(scenes.concat([copy]))) ? copy.id : "";
    }
    function remove(id: string): bool {
        if (plan?.id === id)
            cancel();
        const local = Object.assign({}, library.local, { projects: Object.assign({}, library.local.projects), lists: Object.assign({}, library.local.lists) });
        if (local.applied.id === id)
            local.applied = { id: "", missing: [] };
        delete local.lists[id];
        for (const path of Object.keys(local.projects))
            if (local.projects[path] === id)
                delete local.projects[path];
        return !!find(id) && store(withScenes(scenes.filter(s => s.id !== id), local));
    }
    function exportText(id: string): string {
        const scene = find(id);
        return scene ? SceneModel.exportText(scene) : "";
    }
    // Checked whole before the library changes. Returns the new id, or "" with
    // the reason in `error`.
    function importText(text: string): string {
        const result = SceneModel.importText(text, library);
        if (result.scene)
            return store(withScenes(scenes.concat([result.scene]))) ? result.scene.id : "";
        error = ({
            empty: qsTr("No hay ninguna escena que leer"), large: qsTr("El archivo es demasiado grande para ser una escena"),
            json: qsTr("El archivo está incompleto o no es JSON"), format: qsTr("No es una escena de Cortetsu"),
            future: qsTr("La escena es de una versión más nueva de Cortetsu"), full: qsTr("La biblioteca ya tiene %1 escenas").arg(SceneModel.MAX_SCENES)
        })[result.error] ?? qsTr("La escena no tiene pantallas o nombre válidos");
        return "";
    }

    function compare(a: string, b: string): var {
        const one = find(a), two = find(b);
        return one && two ? SceneModel.compare(one, two) : [];
    }

    // The scene to propose when a project is opened, kept on this machine.
    function forProject(path: string): var { return find(library.local.projects[path] ?? ""); }
    function projectOf(id: string): string {
        return Object.keys(library.local.projects).find(path => library.local.projects[path] === id) ?? "";
    }
    // The wallpaper list a scene brings; null leaves the one there is. It names
    // a folder of this machine, so it is not exported.
    function listOf(id: string): var { return library.local.lists[id] ?? null; }
    function setList(id: string, list: var): bool {
        const lists = Object.assign({}, library.local.lists);
        if (list === null)
            delete lists[id];
        else
            lists[id] = list;
        return !!find(id) && store(withScenes(scenes, Object.assign({}, library.local, { lists })));
    }
    function bindProject(id: string, path: string): bool {
        const projects = Object.assign({}, library.local.projects);
        for (const known of Object.keys(projects))
            if (projects[known] === id)
                delete projects[known];
        if (path) {
            if (!path.startsWith("/")) {
                error = qsTr("Elige una ruta absoluta");
                return false;
            }
            projects[path.length > 1 ? path.replace(/\/+$/, "") : path] = id;
        }
        return store(withScenes(scenes, Object.assign({}, library.local, { projects })));
    }

    // --- Trial --------------------------------------------------------------

    function makePlan(scene: var): var {
        return SceneModel.plan(scene, { outputs, items: CortetsuConfig.desktopWidgets, known: library.local.roles, choice,
            available: type => DesktopWidgets.info(type)?.available === true });
    }
    function describePlan(plan: var): var {
        const lines = [];
        const count = kind => plan.changes.filter(change => change.kind === kind).length;
        const name = type => DesktopWidgets.info(type)?.title ?? type;
        const say = (n, one, many) => { if (n > 0) lines.push(n === 1 ? one : many.arg(n)); };
        say(count("move"), qsTr("Cambia 1 widget"), qsTr("Cambian %1 widgets"));
        say(count("add"), qsTr("Aparece 1 widget nuevo"), qsTr("Aparecen %1 widgets nuevos"));
        say(count("show"), qsTr("Vuelve 1 widget oculto"), qsTr("Vuelven %1 widgets ocultos"));
        say(count("conceal"), qsTr("Se oculta 1 widget, sin borrarlo"), qsTr("Se ocultan %1 widgets, sin borrarlos"));
        say(count("shrink"), qsTr("1 widget se hace más pequeño para caber"), qsTr("%1 widgets se hacen más pequeños para caber"));
        say(count("hub"), qsTr("Cambian las islas del Hub"), qsTr("Cambian las islas del Hub en %1 pantallas"));
        if (plan.changes.length === 0)
            lines.push(qsTr("El escritorio ya está así"));
        for (const item of plan.omitted)
            lines.push(({ "unavailable": qsTr("%1 no está disponible en este equipo"), "unknown": qsTr("Esta versión no conoce el widget «%1»"),
                "taken": qsTr("%1 ya existe aquí con otro contenido"), "full": qsTr("%1 no cabe: hay demasiados widgets"), "no-room": qsTr("%1 no cabe en esa pantalla") })[item.reason].arg(name(item.type)));
        for (const item of plan.conflicts)
            lines.push(qsTr("%1 y %2 se tapan en %3").arg(name(item.a)).arg(name(item.b)).arg(item.output));
        for (const role of plan.missing)
            lines.push(qsTr("Falta la %1. Guardamos su distribución.").arg(roleLabel(role)));
        for (const role of plan.ask)
            lines.push(qsTr("Elige qué monitor es la %1").arg(roleLabel(role)));
        return lines;
    }

    function show(next: var): void {
        const hub = {};
        for (const name of Object.keys(next.hub))
            hub[name] = { "bottomHub.order": next.hub[name].order.join(","), "bottomHub.hidden": next.hub[name].hidden.join(",") };
        // The Hub first: a plan reads the real one, never the trial's.
        plan = next;
        plannedFor = topology;
        DesktopWidgets.preview = next.items;
        CortetsuConfig.screenPreview = hub;
    }
    function preview(id: string, picks = {}): bool {
        const scene = find(id);
        if (!scene)
            return false;
        cancel();
        suggested = "";
        choice = picks;
        show(makePlan(scene));
        return true;
    }
    function choose(role: string, name: string): void {
        if (previewing)
            preview(plan.id, Object.assign({}, choice, { [role]: name }));
    }
    function cancel(): void {
        plan = null;
        plannedFor = "";
        DesktopWidgets.preview = null;
        CortetsuConfig.screenPreview = ({});
    }
    // A monitor came, left or changed size: what was shown no longer holds.
    // The plan is made again and what was moved by hand in the trial is lost,
    // never the preferences.
    onTopologyChanged: Qt.callLater(() => { if (previewing && plannedFor !== topology) replan(); })
    function replan(): void {
        const id = plan.id, picks = Object.assign({}, choice);
        for (const role of Object.keys(picks)) {
            if (!outputs.some(output => output.name === picks[role]))
                delete picks[role];
        }
        preview(id, picks);
        CortetsuToaster.toast(qsTr("Cambiaron las pantallas"), qsTr("La vista previa se calculó otra vez"), "desktop_windows");
    }

    function confirm(): bool {
        if (!previewing)
            return false;
        if (plannedFor !== topology) {
            replan();
            return false;
        }
        const done = plan;
        const after = DesktopWidgets.items;
        const step = { label: trial.label, items: [CortetsuConfig.desktopWidgets, after], hub: {} };
        const roles = Object.assign({}, library.local.roles);
        for (const role of Object.keys(done.assign)) {
            const key = outputs.find(output => output.name === done.assign[role])?.key;
            if (key && outputs.filter(output => output.key === key).length === 1)
                roles[role] = key;
        }
        cancel();
        CortetsuConfig.desktopWidgets = after;
        for (const name of Object.keys(done.hub)) {
            const screen = Quickshell.screens.find(item => item.name === name);
            const wanted = { "bottomHub.order": done.hub[name].order.join(","), "bottomHub.hidden": done.hub[name].hidden.join(",") };
            step.hub[name] = Object.keys(wanted).filter(path => CortetsuConfig.forScreen(screen, path) !== wanted[path])
                .map(path => ({ path, before: CortetsuConfig.screenOverride(screen, path), after: wanted[path] }));
            for (const change of step.hub[name])
                CortetsuConfig.setScreenOverride(screen, change.path, change.after);
        }
        const list = library.local.lists[done.id];
        if (list !== undefined && list !== CortetsuConfig.wallpaperList) {
            step.list = [CortetsuConfig.wallpaperList, list];
            CortetsuConfig.wallpaperList = list;
        }
        CortetsuConfig.save();
        DesktopWidgets.record();
        lastApplied = step;
        store(withScenes(scenes, { roles, projects: library.local.projects, lists: library.local.lists, applied: { id: done.id, missing: done.missing } }));
        return true;
    }

    // Without a trial, for a context: false when a monitor has to be chosen or
    // a person has a trial open, which is not theirs to throw away.
    function applyNow(id: string): bool {
        if (previewing) {
            suggested = id;
            return false;
        }
        if (!preview(id))
            return false;
        if (plan.ask.length > 0) {
            cancel();
            suggested = id;
            return false;
        }
        return confirm();
    }

    // Gives back only what still holds the value the scene wrote. An open trial
    // stays on screen: only the preferences under it change.
    function undo(): bool {
        if (!lastApplied)
            return false;
        const step = lastApplied;
        lastApplied = null;
        CortetsuConfig.desktopWidgets = SceneModel.undo(CortetsuConfig.desktopWidgets, step.items[0], step.items[1]);
        for (const name of Object.keys(step.hub)) {
            const screen = Quickshell.screens.find(item => item.name === name);
            for (const change of screen ? step.hub[name] : []) {
                if (CortetsuConfig.screenOverride(screen, change.path) !== change.after)
                    continue;
                if (change.before === undefined)
                    CortetsuConfig.clearScreenOverride(ScreenPrefs.keyFor(screen), change.path);
                else
                    CortetsuConfig.setScreenOverride(screen, change.path, change.before);
            }
        }
        if (step.list && CortetsuConfig.wallpaperList === step.list[1])
            CortetsuConfig.wallpaperList = step.list[0];
        CortetsuConfig.save();
        DesktopWidgets.record();
        store(withScenes(scenes, Object.assign({}, library.local, { applied: { id: "", missing: [] } })));
        return true;
    }

    readonly property GuardedFile file: GuardedFile {
        path: `${Paths.config}/scenes.json`
        onOpened: reason => root.read(reason, base, missing)
        onSaved: text => {
            root.confirmed = root.stringify(root.library) === text ? root.library : JSON.parse(text);
            root.state = "ok";
            root.error = "";
        }
        onRefused: reason => {
            root.state = reason === "conflict" ? "conflict" : "failed";
            root.error = reason === "conflict" ? qsTr("scenes.json cambió fuera de Cortetsu; tu cambio no se guardó. Vuelve a leer el archivo")
                : qsTr("No se pudo guardar la biblioteca de escenas; el archivo anterior sigue como estaba");
        }
        onAdopted: root.state = "ok"
    }
    function read(reason: string, text: string, missing: bool): void {
        const result = reason || missing ? { library: SceneModel.emptyLibrary(), state: reason || "ok", omitted: 0, adjusted: 0 } : SceneModel.parseLibrary(text);
        // The same library is not a change: who lists the scenes would build again.
        if (JSON.stringify(result.library) !== JSON.stringify(library))
            library = result.library;
        confirmed = library;
        omitted = result.omitted;
        adjusted = result.adjusted;
        state = result.state;
        error = ({
            future: qsTr("scenes.json es de una versión más nueva; no se modifica"),
            broken: qsTr("scenes.json está dañado; no se modifica"),
            empty: qsTr("scenes.json está vacío; no se modifica"),
            partial: qsTr("scenes.json tiene partes que no se entienden; no se modifica"),
            denied: qsTr("No hay permiso para leer scenes.json"),
            unreadable: qsTr("No se pudo leer scenes.json")
        })[state] ?? "";
    }
    function reread(): void { state = "loading"; file.reread(); }
    function saveCopy(): void { file.saveCopy(stringify(library)); }
    function adopt(): void { file.adopt(stringify(library)); }

    IpcHandler {
        target: "scenes"
        function list(): string { return JSON.stringify(root.scenes.map(scene => ({ id: scene.id, label: scene.label }))); }
        function preview(id: string): bool { return root.preview(id); }
        function confirm(): bool { return root.confirm(); }
        function cancel(): void { root.cancel(); }
        function undo(): bool { return root.undo(); }
    }
}
