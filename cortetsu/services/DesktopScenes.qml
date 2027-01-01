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
// and CortetsuConfig.screenPreview. Confirming writes the preferences and then
// the library, and is one step back; closing the shell before that leaves them
// as they were. Between the two writes scene-step.json says what was being
// done, so a cut is finished or offered back at the next start.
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
    // What to know before going on with what could be read.
    property string note: ""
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
    // The step that can be taken back (SceneModel.stepOf), with the number of
    // the operation that made it. It stays until its undo is on disk.
    property var lastApplied: null
    readonly property bool canUndo: lastApplied !== null && !previewing && !busy

    // The change under way: { number, kind, step, phase, want, before, after,
    // local }. One at a time.
    property var op: null
    readonly property bool busy: op !== null
    property int operation: 0
    // How the last one ended: { number, kind, id, ok, reason }. Accepting a
    // request is not an ending.
    property var outcome: null
    signal finished(int number, bool ok, string reason)
    // A step whose values somebody changed in part before it could be finished.
    property var recovery: null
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
        if (previewing || busy)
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
        // Over what there was: the file may say something only another version knows.
        return Object.assign({}, library, { scenes: list, local: local });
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
    // What a file brings, read and not added: { scene, plan, dropped, adjusted, named }.
    property var incoming: null
    function readImport(text: string): bool {
        const result = SceneModel.importText(text, library);
        incoming = result.scene ? Object.assign(result, { plan: makePlan(result.scene) }) : null;
        error = result.scene ? "" : ({
            empty: qsTr("No hay ninguna escena que leer"), large: qsTr("El archivo es demasiado grande para ser una escena"),
            json: qsTr("El archivo está incompleto o no es JSON"), format: qsTr("No es una escena de Cortetsu"),
            future: qsTr("La escena es de una versión más nueva de Cortetsu"), full: qsTr("La biblioteca ya tiene %1 escenas").arg(SceneModel.MAX_SCENES)
        })[result.error] ?? qsTr("La escena no tiene pantallas o nombre válidos");
        return incoming !== null;
    }
    function dropImport(): void { incoming = null; }
    // Adds it, and nothing else: it is not applied nor tied to anything.
    function acceptImport(): string {
        const scene = incoming?.scene;
        incoming = null;
        return scene && !full && store(withScenes(scenes.concat([scene]))) ? scene.id : "";
    }
    // Returns the new id, or "" with the reason in `error`.
    function importText(text: string): string { return readImport(text) ? acceptImport() : ""; }
    // { title, lines } of what is waiting, in the order to read it.
    function describeImport(): var {
        if (!incoming)
            return [];
        const scene = incoming.scene, count = scene.outputs.reduce((n, output) => n + output.widgets.length, 0);
        const adds = [qsTr("«%1», con %2 en %3").arg(scene.label).arg(count === 1 ? qsTr("1 widget") : qsTr("%1 widgets").arg(count))
            .arg(scene.outputs.length === 1 ? qsTr("1 pantalla") : qsTr("%1 pantallas").arg(scene.outputs.length))];
        if (incoming.named)
            adds.push(qsTr("Ya hay otra con ese nombre; se quedan las dos"));
        const fits = [];
        if (incoming.adjusted)
            fits.push(qsTr("Tiene datos que no son de una escena; no se guardan"));
        const shrunk = incoming.plan.changes.filter(change => change.kind === "shrink").length;
        if (shrunk > 0)
            fits.push(shrunk === 1 ? qsTr("1 widget será más pequeño para caber en tus pantallas") : qsTr("%1 widgets serán más pequeños para caber en tus pantallas").arg(shrunk));
        const out = incoming.plan.omitted.map(omittedLine).concat(incoming.plan.missing.map(role => qsTr("La %1 no está conectada").arg(roleLabel(role))));
        if (incoming.dropped > 0)
            out.push(incoming.dropped === 1 ? qsTr("1 widget que no se entiende") : qsTr("%1 widgets que no se entienden").arg(incoming.dropped));
        return [{ title: qsTr("Se añadirán"), lines: adds }, { title: qsTr("Se ajustarán"), lines: fits }, { title: qsTr("No disponibles"), lines: out }].filter(part => part.lines.length > 0);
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

    function makePlan(scene: var, picks = {}): var {
        return Object.assign(SceneModel.plan(scene, { outputs, items: CortetsuConfig.desktopWidgets, known: library.local.roles, choice: picks,
            available: type => DesktopWidgets.info(type)?.available === true }), { revision: JSON.stringify(scene) });
    }
    // Whether the scene can go on the desktop now, and what it would do. It
    // changes nothing: the editor and the contexts both ask here.
    // reason: "", "loading", "missing", "trial" (somebody has one open), "choose".
    // A change under way is not one: the next waits for `finished`.
    function prepare(id: string, picks = {}): var {
        const scene = find(id);
        const next = scene ? makePlan(scene, picks) : null;
        return { plan: next, topology, reason: state === "loading" || !CortetsuConfig.loaded ? "loading" : !scene ? "missing" : previewing ? "trial" : next.ask.length > 0 ? "choose" : "" };
    }
    function omittedLine(item: var): string {
        return ({ "unavailable": qsTr("%1 no está disponible en este equipo"), "unknown": qsTr("Esta versión no conoce el widget «%1»"),
            "taken": qsTr("%1 ya existe aquí con otro contenido"), "full": qsTr("%1 no cabe: hay demasiados widgets"),
            "no-room": qsTr("%1 no cabe en esa pantalla") })[item.reason].arg(DesktopWidgets.info(item.type)?.title ?? item.type);
    }
    // One part per connected monitor it touches, and what is about none.
    function describeOutputs(plan: var): var {
        const parts = outputs.filter(output => Object.values(plan.assign).includes(output.name)).map(output => {
            const own = { changes: plan.changes.filter(c => c.output === output.name), omitted: plan.omitted.filter(o => o.output === output.name),
                conflicts: plan.conflicts.filter(c => c.output === output.name), missing: [], ask: [] };
            return { name: output.name, title: output.model ? `${output.name} · ${output.model}` : output.name, changes: own.changes.length, lines: describePlan(own) };
        });
        const rest = plan.missing.length + plan.ask.length > 0 ? describePlan({ changes: [{ kind: "" }], omitted: [], conflicts: [], missing: plan.missing, ask: plan.ask }) : [];
        return rest.length > 0 ? parts.concat([{ name: "", title: qsTr("Otras pantallas"), changes: 0, lines: rest }]) : parts;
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
            lines.push(omittedLine(item));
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
        if (!scene || busy || !CortetsuConfig.loaded)
            return false;
        cancel();
        suggested = "";
        choice = picks;
        show(makePlan(scene, picks));
        return true;
    }
    function choose(role: string, name: string): void {
        if (previewing)
            preview(plan.id, Object.assign({}, choice, { [role]: name }));
    }
    // Once confirmed there is nothing to give back here: undo does.
    function cancel(): void {
        if (previewing)
            clearTrial();
    }
    function clearTrial(): void {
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

    // True when the change is under way: `finished` and `outcome` say how it ended.
    function confirm(): bool {
        if (!previewing || busy)
            return false;
        if (plannedFor !== topology || plan.revision !== JSON.stringify(trial)) {
            if (trial)
                replan();
            else
                cancel();
            return false;
        }
        const done = plan;
        plan = null;
        return begin("apply", stepFor(done, DesktopWidgets.items), localAfter(done));
    }

    // Without a trial, for a context: false when `prepare` says it cannot be.
    function applyNow(id: string): bool {
        const ready = prepare(id);
        if (ready.reason || busy) {
            suggested = id;
            return false;
        }
        return begin("apply", stepFor(ready.plan, ready.plan.items), localAfter(ready.plan));
    }

    // Gives back only what still holds the value the scene wrote. An open trial
    // stays on screen: only the preferences under it change.
    function undo(): bool { return !!lastApplied && takeBack(lastApplied); }
    // The same for a step kept by somebody else, as a context does.
    function takeBack(raw: var): bool {
        const step = SceneModel.cleanStep(raw);
        return !!step && !busy && CortetsuConfig.loaded && begin("undo", step, Object.assign({}, library.local, { applied: { id: "", missing: [] } }));
    }

    // Whether the desktop is still on that step: nobody has taken it back nor
    // put another scene since.
    function holds(raw: var): bool {
        const step = SceneModel.cleanStep(raw);
        return !!step && (lastApplied ? JSON.stringify(SceneModel.cleanStep(lastApplied)) === JSON.stringify(step) : library.local.applied.id === step.id);
    }

    function prefs(): var { return { items: CortetsuConfig.desktopWidgets, screens: CortetsuConfig.screens, list: CortetsuConfig.wallpaperList }; }
    function setPrefs(value: var): void {
        CortetsuConfig.desktopWidgets = value.items;
        CortetsuConfig.screens = value.screens;
        CortetsuConfig.wallpaperList = value.list;
        // Before asking: a refusal may come back from inside save().
        op.want = CortetsuConfig.revision + 1;
        CortetsuConfig.save();
        CortetsuConfig.flush();
    }
    function stepFor(done: var, items: var): var {
        const hub = [];
        for (const name of Object.keys(done.hub)) {
            const screen = Quickshell.screens.find(item => item.name === name);
            const wanted = { "bottomHub.order": done.hub[name].order.join(","), "bottomHub.hidden": done.hub[name].hidden.join(",") };
            const real = { "bottomHub.order": CortetsuConfig.screenOverride(screen, "bottomHub.order"), "bottomHub.hidden": CortetsuConfig.screenOverride(screen, "bottomHub.hidden") };
            for (const path of Object.keys(wanted))
                if ((real[path] ?? CortetsuConfig.globalValue(path)) !== wanted[path])
                    hub.push({ key: ScreenPrefs.keyFor(screen), name, label: screen.model, path, before: real[path], after: wanted[path] });
        }
        const before = prefs();
        return SceneModel.stepOf(done.id, find(done.id).label, before, { items, list: library.local.lists[done.id] ?? before.list }, hub);
    }
    function localAfter(done: var): var {
        const roles = Object.assign({}, library.local.roles);
        for (const role of Object.keys(done.assign)) {
            const key = outputs.find(output => output.name === done.assign[role])?.key;
            if (key && outputs.filter(output => output.key === key).length === 1)
                roles[role] = key;
        }
        return Object.assign({}, library.local, { roles, applied: { id: done.id, missing: done.missing } });
    }

    // --- One change, from the asking to both files --------------------------
    // intent -> prefs -> library -> done. A failure takes the preferences back
    // (back) and leaves the step that was there before.

    function begin(kind: string, step: var, local: var): bool {
        operation++;
        // What is on trial stays on screen until the preferences say the same.
        op = { number: operation, kind, step, phase: "intent", want: 0, before: null, after: null, local, localBefore: library.local, items: DesktopWidgets.preview };
        intent.put(JSON.stringify({ schema: 1, number: operation, when: Date.now(), kind, step }) + "\n");
        return true;
    }
    function writePrefs(): void {
        const now = prefs();
        const side = op.kind === "apply" ? "after" : "before";
        const next = SceneModel.give(now, op.step, side);
        // Typed in a note while it was on trial.
        const trial = op.kind === "apply" ? DesktopWidgets.preview : null;
        if (trial)
            next.items = trial;
        op.before = now;
        op.after = next;
        op.phase = "prefs";
        const trying = trial !== null;
        setPrefs(next);
        if (trying)
            clearTrial();
        DesktopWidgets.record();
    }
    function writeLibrary(): void {
        op.phase = "library";
        // One that cannot be written keeps what it has: the desktop is what counts.
        if (!writable || !store(withScenes(scenes, op.local)))
            finish(true, "");
    }
    // Back to what there was, and only where nobody has been since.
    function takePrefsBack(): void {
        const now = prefs();
        setPrefs(JSON.stringify(now) === JSON.stringify(op.after) ? op.before : SceneModel.give(now, op.step, op.kind === "apply" ? "before" : "after"));
        DesktopWidgets.record();
    }
    function finish(ok: bool, reason: string): void {
        const done = op;
        op = null;
        if (ok)
            lastApplied = done.kind === "apply" ? Object.assign({ number: done.number }, done.step) : null;
        if (reason === "recovery")
            recovery = done.step;
        else
            intent.put("{}\n");
        outcome = { number: done.number, kind: done.kind, id: done.step.id, ok, reason };
        if (!ok) {
            error = reason === "recovery" ? qsTr("No se pudo guardar ni volver atrás del todo. Elige qué dejar")
                : done.kind === "apply" ? qsTr("No se pudo guardar «%1»; el escritorio sigue como estaba").arg(done.step.label)
                : qsTr("No se pudo guardar; «%1» sigue puesta y puedes deshacerla otra vez").arg(done.step.label);
            CortetsuToaster.toast(qsTr("Escena"), error, "error");
        }
        finished(done.number, ok, reason);
    }
    Connections {
        target: CortetsuConfig
        enabled: root.busy
        function onStoredRevisionChanged(): void {
            const op = root.op;
            if (!op || CortetsuConfig.storedRevision < op.want)
                return;
            if (op.phase === "prefs")
                root.writeLibrary();
            else if (op.phase === "back")
                root.finish(false, op.reason);
        }
        function onFailedRevisionChanged(): void {
            const op = root.op;
            if (!op || CortetsuConfig.failedRevision < op.want)
                return;
            if (op.phase === "prefs") {
                // The disk still says what it said: only the memory moved.
                op.phase = "";
                root.takePrefsBack();
                root.finish(false, "prefs");
            } else if (op.phase === "back") {
                root.finish(false, "recovery");
            }
        }
    }
    function libraryAnswered(ok: bool): void {
        if (op?.phase !== "library")
            return;
        if (ok) {
            if (!pending)
                finish(true, "");
            return;
        }
        op.phase = "back";
        op.reason = "library";
        library = withScenes(scenes, op.localBefore);
        if (!pending && state === "failed")
            state = "ok";
        takePrefsBack();
    }

    // --- A change that was cut short ----------------------------------------

    readonly property FileView intent: FileView {
        id: intent
        property bool writing: false
        property string next: ""
        // Which operation the text on its way belongs to; 0 for none.
        property int about: 0
        path: `${Paths.state}/scene-step.json`
        printErrors: false
        atomicWrites: true
        function put(text: string): void {
            if (writing) {
                next = text;
                return;
            }
            // FileView writes nothing, and answers nothing, for what it has.
            if (text === intent.text())
                return;
            writing = true;
            about = root.op?.phase === "intent" ? root.op.number : 0;
            setText(text);
        }
        function answered(ok: bool): void {
            const mine = about;
            writing = false;
            if (next) {
                const text = next;
                next = "";
                put(text);
            } else if (root.op?.phase === "intent" && root.op.number === mine) {
                if (ok) {
                    root.writePrefs();
                } else {
                    if (root.op.kind === "apply")
                        root.clearTrial();
                    root.finish(false, "intent");
                }
            }
        }
        onSaved: Qt.callLater(answered, true)
        onSaveFailed: Qt.callLater(answered, false)
        onLoaded: root.cut = text()
    }
    // What the file said when the shell started.
    property string cut: ""
    readonly property bool canRecover: cut !== "" && CortetsuConfig.loaded && state !== "loading"
    onCanRecoverChanged: if (canRecover) Qt.callLater(recover)
    function recover(): void {
        const text = cut;
        cut = "";
        let said = null;
        try { said = JSON.parse(text); } catch (error) {}
        const step = said?.schema === 1 ? SceneModel.cleanStep(said.step) : null;
        if (!step || busy)
            return;
        const side = SceneModel.sideOf(prefs(), step);
        if (side === "mixed") {
            recovery = step;
            return;
        }
        // The preferences are written whole: what is left is the library.
        const applied = side === "after" ? { id: step.id, missing: library.local.applied.id === step.id ? library.local.applied.missing : [] } : { id: "", missing: [] };
        if (writable && find(step.id) && applied.id !== library.local.applied.id && (side === "after" || library.local.applied.id === step.id))
            store(withScenes(scenes, Object.assign({}, library.local, { applied })));
        if (side === "after")
            lastApplied = Object.assign({ number: 0 }, step);
        intent.put("{}\n");
    }
    // Asked for at the start by who saw the file: being here is enough.
    function resume(): void {}
    function keepCurrent(): void { recovery = null; intent.put("{}\n"); }
    function giveBack(): bool {
        const step = recovery;
        if (!step || busy)
            return false;
        recovery = null;
        return takeBack(step);
    }

    readonly property GuardedFile file: GuardedFile {
        path: `${Paths.config}/scenes.json`
        onOpened: reason => root.read(reason, base, missing)
        onSaved: text => {
            root.confirmed = root.stringify(root.library) === text ? root.library : JSON.parse(text);
            root.state = "ok";
            root.error = "";
            root.libraryAnswered(true);
        }
        onRefused: reason => {
            root.state = reason === "conflict" ? "conflict" : "failed";
            root.error = reason === "conflict" ? qsTr("scenes.json cambió fuera de Cortetsu; tu cambio no se guardó. Vuelve a leer el archivo")
                : qsTr("No se pudo guardar la biblioteca de escenas; el archivo anterior sigue como estaba");
            root.libraryAnswered(false);
        }
        onAdopted: root.state = "ok"
    }
    function read(reason: string, text: string, missing: bool): void {
        const result = reason || missing ? { library: SceneModel.emptyLibrary(), state: reason || "ok", omitted: 0, adjusted: 0, notes: [] } : SceneModel.parseLibrary(text);
        // The same library is not a change: who lists the scenes would build again.
        if (JSON.stringify(result.library) !== JSON.stringify(library))
            library = result.library;
        confirmed = library;
        const links = result.notes.filter(note => note.reason === "link").length;
        note = links === 0 ? "" : links === 1 ? qsTr("1 enlace con una pantalla, un proyecto o una lista no se entiende; las escenas están enteras si no se dice otra cosa")
            : qsTr("%1 enlaces con pantallas, proyectos o listas no se entienden; las escenas están enteras si no se dice otra cosa").arg(links);
        omitted = result.omitted - links;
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
        // How the last change ended; accepting one is not an ending.
        function result(): string { return root.busy ? "pending" : root.outcome ? root.outcome.ok ? "ok" : `failed ${root.outcome.reason}` : "none"; }
    }
}
