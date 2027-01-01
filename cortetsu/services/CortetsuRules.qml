pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"
import "../utils"
import "RuleModel.js" as Model
import "StoredFile.js" as Stored

// The user's rules ($XDG_CONFIG_HOME/cortetsu/rules.json) and the only place
// that runs them. It listens to what the shell already knows and asks each
// setting's owner; the scripts in the hooks folder are something else and are
// not touched from here.
Singleton {
    id: root

    // What Ajustes shows and edits. It runs nothing: what runs is `active`.
    property var rules: []
    // The rules on disk. A change counts once it can be read back from there.
    property var confirmed: []
    readonly property bool pending: JSON.stringify(rules) !== JSON.stringify(confirmed)
    // As they were saved, less the ones just turned off: that does not wait.
    readonly property var active: confirmed.filter(rule => rule.enabled && rules.some(draft => draft.id === rule.id && draft.enabled))
    // "loading"; "ok"; "failed" (the last change is not on disk); or one of the
    // read only ones: "partial", "empty", "broken", "future", "denied",
    // "unreadable", "conflict".
    property string state: "loading"
    property string error: ""
    property int omitted: 0
    property int adjusted: 0
    // What else the file says and this version does not know: it goes back with it.
    property var rest: ({})
    // What to know before going on with what could be read.
    property string note: ""
    readonly property bool writable: Stored.WRITABLE.includes(state)
    readonly property bool watching: active.length > 0

    // When each rule last ran, the rules behind the event being handled, and
    // what each rule wrote: { ruleId: { kind: { before, after } } }.
    property var last: ({})
    property var chain: []
    property var wrote: ({})

    function find(id: string): var { return rules.find(rule => rule.id === id) ?? null; }

    // What is known now. A fact with no source stays undefined.
    function facts(): var {
        const now = new Date();
        return {
            onBattery: CortetsuPower.hasBattery ? CortetsuPower.onBattery : undefined,
            gameRunning: CortetsuHypr.steamGameWindows.length > 0,
            externalMonitor: Quickshell.screens.some(screen => !/^(eDP|LVDS|DSI|HEADLESS|WL|X11|WAYLAND)-|^FALLBACK$/i.test(screen.name)),
            context: CortetsuContexts.loaded ? CortetsuContexts.activeId : undefined,
            minute: now.getHours() * 60 + now.getMinutes()
        };
    }

    // --- Running --------------------------------------------------------------

    // The first readings after a start are how things already were, not
    // something that has just happened.
    property bool ready: false
    readonly property Timer warmup: Timer {
        interval: 5000
        running: root.watching
        onTriggered: root.ready = true
    }
    function handle(event: var): void {
        if (!watching || !ready)
            return;
        const result = Model.step(active, event, facts(), last, CortetsuContexts.ownedDomains(), Date.now(), chain);
        last = result.last;
        for (const note of result.notes)
            DecisionLog.add("rule", note.rule, note.detail, "skipped", note.reason);
        for (const action of result.run)
            run(action);
    }
    function read(kind: string): var {
        return kind === "context" ? CortetsuContexts.activeId : CortetsuContexts.read(kind);
    }
    function run(action: var): void {
        const { rule, kind, value } = action;
        if (kind === "notice") {
            CortetsuToaster.toast(find(rule)?.name ?? "", value, "bolt");
            DecisionLog.add("rule", rule, kind, "applied", "");
            return;
        }
        if (kind === "scene") {
            const known = DesktopScenes.suggest(value);
            DecisionLog.add("rule", rule, kind, known ? "asked" : "failed", known ? "" : "missing");
            return;
        }
        const before = read(kind);
        if (before === value) {
            DecisionLog.add("rule", rule, kind, "applied", "already");
            return;
        }
        if (kind === "context") {
            // What this sets off belongs to the same chain.
            const outer = chain;
            chain = outer.concat([rule]);
            const done = value === "" ? (CortetsuContexts.deactivate(false), true) : CortetsuContexts.activate(value, false, true);
            chain = outer;
            DecisionLog.add("rule", rule, kind, done ? "applied" : "failed", done ? "" : "missing");
            if (!done)
                return;
        } else {
            CortetsuContexts.write(kind, value);
            CortetsuContexts.asked = Object.assign({}, CortetsuContexts.asked, { [kind]: false });
            DecisionLog.add("rule", rule, kind, "asked", "", value);
        }
        const mine = Object.assign({}, wrote[rule] ?? {});
        mine[kind] = { before: mine[kind] && mine[kind].after === before ? mine[kind].before : before, after: value };
        wrote = Object.assign({}, wrote, { [rule]: mine });
    }
    // Gives back what a rule wrote and still stands.
    function restore(id: string): int {
        const mine = wrote[id] ?? {};
        let count = 0;
        for (const kind of Object.keys(mine)) {
            if (read(kind) !== mine[kind].after || CortetsuContexts.ownedByAutomation(kind))
                continue;
            if (kind === "context")
                mine[kind].before ? CortetsuContexts.activate(mine[kind].before, false, true) : CortetsuContexts.deactivate(false);
            else
                CortetsuContexts.write(kind, mine[kind].before);
            DecisionLog.add("rule", id, kind, "restored", "");
            count++;
        }
        const rest = Object.assign({}, wrote);
        delete rest[id];
        wrote = rest;
        return count;
    }

    property int level: -1
    property int games: -1
    property int monitors: -1
    onWatchingChanged: { level = CortetsuPower.percent; games = CortetsuHypr.steamGameWindows.length; monitors = Quickshell.screens.length; }
    readonly property Connections powerEvents: Connections {
        target: CortetsuPower
        enabled: root.watching
        function onOnBatteryChanged(): void {
            root.handle({ kind: CortetsuPower.onBattery ? "power-disconnected" : "power-connected" });
        }
        function onPercentChanged(): void {
            const from = root.level;
            root.level = CortetsuPower.percent;
            if (CortetsuPower.onBattery)
                root.handle({ kind: "battery-low", from, to: root.level });
        }
    }
    readonly property Connections gameEvents: Connections {
        target: CortetsuHypr
        enabled: root.watching
        function onSteamGameWindowsChanged(): void {
            const from = root.games;
            root.games = CortetsuHypr.steamGameWindows.length;
            if ((from > 0) !== (root.games > 0))
                root.handle({ kind: root.games > 0 ? "game-started" : "game-ended" });
        }
    }
    readonly property Connections monitorEvents: Connections {
        target: Quickshell
        enabled: root.watching
        function onScreensChanged(): void {
            const from = root.monitors;
            root.monitors = Quickshell.screens.length;
            if (from !== root.monitors)
                root.handle({ kind: root.monitors > from ? "monitor-added" : "monitor-removed" });
        }
    }
    readonly property Connections contextEvents: Connections {
        target: CortetsuContexts
        enabled: root.watching && CortetsuContexts.loaded
        function onActiveIdChanged(): void { root.handle({ kind: "context-changed" }); }
    }

    // --- Editing ----------------------------------------------------------------

    function store(next: var): bool {
        if (!writable) {
            error = error || qsTr("Las reglas todavía no se pueden cambiar");
            // Kept as a draft until the file is read again: turning one off
            // holds from now on.
            if (state === "conflict")
                rules = next;
            return false;
        }
        error = "";
        rules = next;
        disk.write(Model.stringify(next, rest));
        return true;
    }
    // Sends the pending change again, or drops it.
    function retry(): void { if (pending) store(rules); }
    function discard(): void { if (writable) { rules = confirmed; state = "ok"; error = ""; } }
    function add(name: string): string {
        const id = Model.newId(rules);
        const rule = Model.clean({ name, trigger: "power-disconnected" }, id);
        return rule && rules.length < Model.MAX_RULES && store(rules.concat([rule])) ? id : "";
    }
    // Changes one rule. One that would set itself off is refused, and said.
    function change(id: string, patch: var): bool {
        const was = find(id);
        const next = was && !was.raw ? Model.clean(Object.assign({}, was, patch), id) : null;
        if (!next)
            return false;
        if (next.enabled && Model.cycle(next, rules)) {
            error = qsTr("«%1» volvería a dispararse a sí misma: cambia de contexto y espera un cambio de contexto").arg(next.name);
            return false;
        }
        if (was.enabled && !next.enabled)
            restore(id);
        return store(rules.map(rule => rule.id === id ? next : rule));
    }
    function remove(id: string): bool {
        if (!writable || !find(id))
            return false;
        restore(id);
        return store(rules.filter(rule => rule.id !== id));
    }
    function setCondition(id: string, kind: string, value: var, not = false): bool {
        const rest = (find(id)?.conditions ?? []).filter(condition => condition.kind !== kind);
        return change(id, { conditions: value === undefined ? rest : rest.concat([{ kind, value, not }]) });
    }
    function setAction(id: string, kind: string, value: var): bool {
        const actions = (find(id)?.actions ?? []).filter(action => action.kind !== kind).concat(value === undefined ? [] : [{ kind, value }]);
        return change(id, actions.length > 0 ? { actions } : { actions, enabled: false });
    }
    // The rule's own event, a burst and a clock put back; nothing is written.
    // `now` and the facts are the same for every trial that is compared.
    function simulate(ids: var, now = Date.now()): var {
        const chosen = rules.filter(rule => ids.includes(rule.id)).map(rule => Object.assign({}, rule, { enabled: rule.unknown === 0 && rule.actions.length > 0 }));
        return chosen.length > 0 ? Model.simulate(chosen, Model.examples(chosen[0], facts(), now), CortetsuContexts.ownedDomains()) : [];
    }

    readonly property GuardedFile disk: GuardedFile {
        path: `${Paths.config}/rules.json`
        onOpened: reason => root.load(reason, base, missing)
        onSaved: text => {
            // Only what was written: there may be a newer change on its way.
            root.confirmed = Model.stringify(root.rules, root.rest) === text ? root.rules : Model.parse(text).rules;
            root.state = "ok";
            root.error = "";
        }
        onRefused: reason => {
            root.state = reason === "conflict" ? "conflict" : "failed";
            root.error = reason === "conflict" ? qsTr("rules.json cambió fuera de Cortetsu; tu cambio no se guardó. Vuelve a leer el archivo")
                : qsTr("No se pudieron guardar las reglas; el archivo anterior sigue como estaba");
        }
        onAdopted: root.state = "ok"
    }
    function load(reason: string, text: string, missing: bool): void {
        const result = reason || missing ? { rules: [], rest: {}, state: reason || "ok", omitted: 0, adjusted: 0, notes: [] } : Model.parse(text);
        // By hand in the file, or from before this check: off, and said.
        confirmed = rules = result.rules.map((rule, i, all) => rule.enabled && Model.cycle(rule, all) ? Object.assign({}, rule, { enabled: false }) : rule);
        rest = result.rest;
        const clashes = result.notes.filter(note => note.reason === "duplicate" || note.reason === "conflict").length;
        note = clashes === 0 ? "" : clashes === 1 ? qsTr("1 regla repite el identificador de otra: en la copia recibe uno nuevo, o se queda fuera si es de otra versión")
            : qsTr("%1 reglas repiten el identificador de otra: en la copia reciben uno nuevo, o se quedan fuera si son de otra versión").arg(clashes);
        omitted = result.omitted;
        adjusted = result.adjusted;
        state = result.state;
        error = ({
            future: qsTr("rules.json es de una versión más nueva; no se modifica"),
            broken: qsTr("rules.json está dañado; no se modifica"),
            empty: qsTr("rules.json está vacío; no se modifica"),
            partial: qsTr("rules.json tiene partes que no se entienden; no se modifica y sus reglas están apagadas"),
            denied: qsTr("No hay permiso para leer rules.json"),
            unreadable: qsTr("No se pudo leer rules.json")
        })[state] ?? "";
    }
    function reread(): void { state = "loading"; disk.reread(); }
    function saveCopy(): void { disk.saveCopy(Model.stringify(rules, rest)); }
    function adopt(): void { disk.adopt(Model.stringify(rules, rest)); }
}
