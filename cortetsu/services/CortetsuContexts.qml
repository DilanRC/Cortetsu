pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules"
import "ContextModel.js" as Model

// Contexts (Universidad, Desarrollo, Gaming, Batería and the user's own).
// A context is not a new authority: it writes each setting through the
// owner that already has it, remembers what was there before, and on
// deactivation puts back only what still holds the context's value. The
// state lives in $XDG_STATE_HOME/cortetsu/contexts.json:
//   custom    the user's contexts
//   active    the id of the active context, "" for none
//   applied   what the active context changed
//   restore   the values those settings had before
//   skipped   settings left to the automation coordinator
// A shell restart reads the file and keeps the context active; preferences
// already hold the applied values, and Orbital's hold follows `orbitalHold`.
Singleton {
    id: root

    readonly property string statePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/contexts.json`
    readonly property var keys: Model.KEYS
    readonly property var builtin: Model.BUILTIN

    property var record: Model.emptyState()
    // false until the file was read; a broken file keeps it false so the
    // first write is a deliberate user action, never the startup.
    property bool loaded: false
    property string error: ""
    property string notice: ""

    readonly property var contexts: builtin.concat(record.custom)
    readonly property string activeId: record.active
    readonly property var active: contexts.find(c => c.id === record.active) ?? null
    readonly property var skipped: record.skipped
    readonly property var custom: record.custom
    readonly property var automation: record.automation
    readonly property bool manualOverride: record.manualOverride
    readonly property bool automaticActive: record.automatic
    readonly property string automaticCandidate: !loaded || manualOverride ? "" : Model.automaticContext(
        automation, automation.gaming ? CortetsuHypr.steamGameWindows
            .filter(window => (window.lastIpcObject?.fullscreen ?? 0) > 1)
            .map(window => CortetsuHypr.steamGameId(window)) : [], CortetsuPower.onBattery)

    readonly property var orbitalProfiles: loaded ? record.wallpaperProfiles[activeId] ?? {} : ({})
    readonly property var orbitalOverrides: loaded ? record.wallpaperOverrides : []

    function nextWallpaperRevision(): int { return (record.wallpaperRevision + 1) % 2147483647; }

    function bindOrbitalProfile(id: string, monitor: string, name: string): void {
        if (!loaded || !contexts.some(c => c.id === id))
            return;
        const profiles = Object.assign({}, record.wallpaperProfiles[id] ?? {});
        if (name)
            profiles[monitor] = name;
        else
            delete profiles[monitor];
        const all = Object.assign({}, record.wallpaperProfiles);
        const valid = Model.cleanWallpaperProfiles(profiles);
        if (Object.keys(valid).length)
            all[id] = valid;
        else
            delete all[id];
        const overrides = id === activeId ? orbitalOverrides.filter(output => output !== monitor)
            : record.wallpaperOverrides;
        commit(Object.assign({}, record, { wallpaperProfiles: all, wallpaperOverrides: overrides, wallpaperRevision: nextWallpaperRevision() }));
    }

    function overrideOrbitalProfile(id: string, revision: int, monitor: string): void {
        if (loaded && id === activeId && revision === record.wallpaperRevision && Object.prototype.hasOwnProperty.call(orbitalProfiles, monitor)
                && !orbitalOverrides.includes(monitor)) {
            commit(Object.assign({}, record, { wallpaperOverrides: orbitalOverrides.concat([monitor]) }));
        }
    }

    function configureAutomation(changes: var): void {
        if (!loaded)
            return;
        commit(Object.assign({}, record, { automation: Model.cleanAutomation(Object.assign({}, automation, changes)) }));
        autoDebounce.restart();
    }

    function configureSteamIds(value: string): void {
        const ids = value.split(",").map(id => id.trim()).filter(Boolean);
        if (ids.length > 32 || ids.some(id => !/^[1-9][0-9]{0,11}$/.test(id))) {
            error = qsTr("Usa hasta 32 IDs numéricos de Steam separados por comas");
            return;
        }
        error = "";
        configureAutomation({ steamIds: ids });
    }

    function resumeAutomation(): void {
        if (!loaded)
            return;
        commit(Object.assign({}, record, { manualOverride: false }));
        autoDebounce.restart();
    }

    onAutomaticCandidateChanged: autoDebounce.restart()
    onLoadedChanged: if (loaded) autoDebounce.restart()

    Timer {
        id: autoDebounce
        interval: 2500
        onTriggered: {
            if (!root.loaded || root.manualOverride)
                return;
            const target = root.automaticCandidate;
            if (target) {
                if (target !== root.activeId)
                    root.activate(target, true);
                else if (!root.automaticActive)
                    root.commit(Object.assign({}, root.record, { automatic: true }));
            } else if (root.automaticActive) {
                root.deactivate(false);
            }
        }
    }
    // The one source of Orbital's hold. Orbital binds to it and is created
    // at start-up (the wallpaper uses it), so this singleton and its state
    // file load with the shell: a session restarted with Gaming active holds
    // animated wallpapers from its first frame, not when a surface opens.
    readonly property bool orbitalHold: record.active.length > 0 && record.applied.orbitalHold === true

    function describe(key: string): string { return Model.describe(key); }

    // The automation coordinator, when the shell has one. Its enabled
    // domains own notifications, game mode and power.
    readonly property var policies: ShellState.shellRoot?.policyBridge ?? null

    function ownedDomains(): var {
        if (!policies)
            return [];
        return ["notifications", "gamemode", "power"].filter(d => policies.activation(d)?.enabled === true);
    }

    // Whether activating now would leave `key` to the coordinator.
    function ownedByAutomation(key: string): bool {
        const domain = keys[key]?.domain;
        return !!domain && ownedDomains().includes(domain);
    }

    // A CortetsuConfig setting by its dotted key: the object that holds it
    // and the property's name ("bottomHub.spacing" → bottomHub, "spacing").
    function configSlot(key: string): var {
        const path = key.split(".");
        let target = CortetsuConfig;
        for (let i = 0; i < path.length - 1; i++)
            target = target[path[i]];
        return [target, path[path.length - 1]];
    }

    function read(key: string): var {
        switch (key) {
        case "dnd": return Notifs.dnd;
        case "gameMode": return GameMode.desired ?? GameMode.enabled;
        case "powerProfile": return CortetsuPower.profile;
        case "orbitalHold": return root.orbitalHold;
        }
        const [target, name] = configSlot(key);
        return target[name];
    }

    function write(key: string, value): void {
        switch (key) {
        case "themeId": CortetsuConfig.selectTheme(value); return;
        case "dnd": Notifs.setDnd(value); return;
        case "gameMode": GameMode.setEnabled(value); return;
        // Orbital.hold follows `orbitalHold`, which the commit after
        // writeAll sets: there is nothing to write here.
        case "orbitalHold": return;
        case "powerProfile": CortetsuPower.setProfile(value); return;
        }
        const [target, name] = configSlot(key);
        target[name] = value;
    }

    function currentValues(keys: var): var {
        const out = ({});
        for (const key of keys)
            out[key] = read(key);
        return out;
    }

    function writeAll(values: var): void {
        for (const key of Model.ORDER)
            if (key in values)
                write(key, values[key]);
        CortetsuConfig.save();
    }

    // Deactivate, then activate: switching contexts never stacks two
    // snapshots, and the second context starts from the user's own values.
    // `byRule`: asked by a rule, which neither pauses nor resumes the
    // automatic change.
    // In order: what cannot work is refused before anything moves, the theme
    // before what it brings with it, the scene, and what other programs answer
    // for last. Those are looked at again when they have had time (settle).
    function activate(id: string, automatic = false, byRule = false): bool {
        const context = contexts.find(c => c.id === id);
        if (!context || !loaded)
            return false;
        if (context.scene && !DesktopScenes.find(context.scene)) {
            error = qsTr("La escena de «%1» ya no está; no se cambió nada").arg(context.name);
            DecisionLog.add("context", id, "scene", "failed", "missing");
            return false;
        }
        error = "";
        // Notifications and game mode answer asynchronously: what deactivate
        // just asked for counts as current, or a second context wanting the
        // same value would think it is already there.
        outputBack = "";
        const pending = record.active.length > 0 ? deactivate(false, true) : ({});
        const settings = Object.assign({}, context.settings);
        // Gaming asks for performance with the charger only: on battery the
        // power supply is the limit and the game lasts less.
        if (context.builtin && settings.powerProfile === "performance" && CortetsuPower.onBattery)
            delete settings.powerProfile;
        const current = Object.assign(currentValues(Object.keys(settings)), pending);
        const step = Model.plan(settings, current, ownedDomains());
        writeAll(step.apply);
        commit(Object.assign({}, record, { active: id, applied: step.apply, restore: step.restore, skipped: step.skipped,
            automatic, manualOverride: byRule ? record.manualOverride : !automatic, wallpaperOverrides: [], wallpaperRevision: nextWallpaperRevision() }));
        notice = step.skipped.length > 0
            ? qsTr("%1 activo. La automatización conserva: %2").arg(context.name).arg(step.skipped.map(Model.describe).join(", "))
            : qsTr("%1 activo").arg(context.name);
        const wanted = {};
        for (const key of Object.keys(step.apply))
            wanted[key] = true;
        asked = wanted;
        for (const key of Object.keys(step.apply))
            DecisionLog.add("context", id, key, settled(key) ? "asked" : "applied", "");
        for (const key of step.skipped)
            DecisionLog.add("context", id, key, "skipped", "owned");
        if (context.scene) {
            const done = DesktopScenes.applyNow(context.scene);
            sceneStep = done ? DesktopScenes.lastApplied : null;
            DecisionLog.add("context", id, "scene", done ? "applied" : "failed", done ? "" : "choose");
        }
        if (context.output)
            sendTo(id, context.output);
        CortetsuToaster.toast(qsTr("Contexto"), notice, context.icon);
        failures = [];
        settle.restart();
        return true;
    }

    // The step that put the context's scene on the desktop, null for none. Only
    // this run knows how to give the previous one back.
    property var sceneStep: null
    // The output a context chose, and the one there was: { before, after }.
    property var outputWrote: null
    // What leaving a context has just asked for: PipeWire has not answered yet.
    property string outputBack: ""
    function sendTo(id: string, name: string): void {
        const node = CortetsuAudio.sinks.find(item => item.name === name);
        DecisionLog.add("context", id, "output", node ? "asked" : "failed", node ? "" : "missing");
        if (!node)
            return;
        outputWrote = { before: outputBack || (CortetsuAudio.sink?.name ?? ""), after: name };
        CortetsuAudio.setAudioSink(node);
    }
    // Settings of the active context whose owner did not do what was asked.
    property var failures: []
    // What this activation asked for and nobody has asked against since.
    property var asked: ({})
    // Those whose owner answers later.
    function settled(key: string): bool { return ["dnd", "gameMode", "powerProfile"].includes(key); }
    function observed(key: string): var { return key === "gameMode" ? GameMode.enabled : read(key); }
    function retry(key: string): void {
        if (!failures.includes(key) || !(key in record.applied) || ownedByAutomation(key))
            return;
        failures = failures.filter(item => item !== key);
        write(key, record.applied[key]);
        DecisionLog.add("context", activeId, key, "asked", "retry");
        settle.restart();
    }
    Timer {
        id: settle
        interval: 6000
        onTriggered: {
            const late = Object.keys(root.record.applied).filter(key => root.settled(key) && !root.failures.includes(key)
                && root.observed(key) !== root.record.applied[key] && root.asked[key] === true);
            if (late.length === 0)
                return;
            root.failures = root.failures.concat(late);
            for (const key of late)
                DecisionLog.add("context", root.activeId, key, "failed", "unconfirmed");
            root.notice = qsTr("Se aplicó «%1». %2 sigue pendiente").arg(root.active?.name ?? "").arg(late.map(Model.describe).join(", "));
            CortetsuToaster.toast(qsTr("Contexto"), root.notice, "warning");
        }
    }

    // `switching`: another context comes right after and saves both changes as
    // one, so nobody sees a moment without a context.
    function deactivate(manual = true, switching = false): var {
        if (!loaded)
            return ({});
        if (record.active.length === 0) {
            if (manual && !manualOverride)
                commit(Object.assign({}, record, { manualOverride: true }));
            return ({});
        }
        const back = Model.undo(record.applied, record.restore, currentValues(Object.keys(record.applied)));
        const name = active?.name ?? "";
        const id = record.active;
        settle.stop();
        failures = [];
        writeAll(back);
        for (const key of Object.keys(back))
            DecisionLog.add("context", id, key, "restored", "");
        if (outputWrote) {
            const back = CortetsuAudio.sinks.find(item => item.name === outputWrote.before);
            // Still on the one before: the change was asked for and not answered.
            if (back && [outputWrote.before, outputWrote.after].includes(CortetsuAudio.sink?.name)) {
                CortetsuAudio.setAudioSink(back);
                outputBack = outputWrote.before;
            }
            outputWrote = null;
        }
        // A scene applied by hand since then is not the context's to undo.
        if (sceneStep && DesktopScenes.lastApplied === sceneStep)
            DesktopScenes.undo();
        sceneStep = null;
        if (switching)
            return back;
        commit(Object.assign({}, record, { active: "", applied: ({}), restore: ({}), skipped: [],
            automatic: false, manualOverride: manual || manualOverride, wallpaperOverrides: [], wallpaperRevision: nextWallpaperRevision() }));
        notice = qsTr("%1 desactivado; se restauraron %2 ajustes").arg(name).arg(Object.keys(back).length);
        return back;
    }

    // The charger came back with a context that wants performance: the AC and
    // battery service has just set its own profile, so this asks after it.
    function boost(): void {
        if (active?.settings.powerProfile !== "performance" || CortetsuPower.onBattery
                || ownedByAutomation("powerProfile") || CortetsuPower.profile === "performance")
            return;
        const before = CortetsuPower.profile;
        CortetsuPower.setProfile("performance");
        commit(Object.assign({}, record, { applied: Object.assign({}, record.applied, { powerProfile: "performance" }),
            restore: Object.assign({}, record.restore, { powerProfile: before }) }));
    }

    Connections {
        target: CortetsuPower
        function onOnBatteryChanged(): void {
            if (CortetsuPower.onBattery)
                boostDelay.stop();
            else
                boostDelay.restart();
        }
    }
    Timer {
        id: boostDelay
        // More than the 4 s that service takes to notice.
        interval: 8000
        onTriggered: root.boost()
    }

    function toggle(id: string): void {
        if (record.active === id)
            deactivate();
        else
            activate(id);
    }

    // Saves the current values of `keys` as a new context, or copies one.
    function duplicate(id: string): string {
        const source = contexts.find(c => c.id === id);
        if (!source || record.custom.length >= 32)
            return "";
        const copy = Model.clean({ name: qsTr("%1 (copia)").arg(source.name), icon: source.icon,
                                   summary: source.summary, settings: source.settings, scene: source.scene, output: source.output }, Model.newId(record.custom));
        commit(Object.assign({}, record, { custom: record.custom.concat([copy]) }));
        return copy.id;
    }

    function update(id: string, changes: var): bool {
        const index = record.custom.findIndex(c => c.id === id);
        if (index < 0)
            return false;
        const next = Model.clean(Object.assign({}, record.custom[index], changes), id);
        if (!next)
            return false;
        const custom = record.custom.slice();
        custom[index] = next;
        commit(Object.assign({}, record, { custom }));
        // Editing the active context applies the edit now: it is undone and
        // applied again, so what it changed stays exactly what it holds.
        if (record.active === id && JSON.stringify(changes.settings ?? null) !== "null")
            activate(id);
        return true;
    }

    // One setting of a custom context: a value sets it, undefined drops it.
    function setSetting(id: string, key: string, value): bool {
        const context = record.custom.find(c => c.id === id);
        if (!context || !keys[key])
            return false;
        const settings = Object.assign({}, context.settings);
        if (value === undefined)
            delete settings[key];
        else if (Model.validValue(key, value))
            settings[key] = value;
        else
            return false;
        return update(id, { settings });
    }

    function remove(id: string): void {
        if (record.active === id)
            deactivate();
        const profiles = Object.assign({}, record.wallpaperProfiles);
        delete profiles[id];
        commit(Object.assign({}, record, { custom: record.custom.filter(c => c.id !== id), wallpaperProfiles: profiles }));
    }

    function exportTo(id: string, path: string): void {
        const context = contexts.find(c => c.id === id);
        error = "";
        if (!context || !path.startsWith("/")) {
            error = qsTr("Elige una ruta absoluta");
            return;
        }
        const text = Model.exportText(context);
        // Same file, same text: FileView writes nothing and emits no saved.
        if (transfer.path === path && transfer.text() === text) {
            notice = qsTr("Contexto exportado a %1").arg(path);
            return;
        }
        transfer.mode = "export";
        transfer.path = path;
        transfer.setText(text);
    }

    function importFrom(path: string): void {
        error = "";
        if (!path.startsWith("/")) {
            error = qsTr("Elige una ruta absoluta");
            return;
        }
        transfer.mode = "import";
        transfer.path = path;
        transfer.reload();
    }

    function commit(next: var): void {
        record = next;
        loaded = true;
        store.setText(JSON.stringify(next, null, 2) + "\n");
    }

    FileView {
        id: store
        path: root.statePath
        printErrors: false
        onLoaded: {
            const parsed = Model.parseState(text());
            if (parsed === null) {
                root.error = qsTr("contexts.json no se pudo leer; no se modificará hasta que cambies un contexto");
                return;
            }
            root.record = parsed;
            root.loaded = true;
        }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound)
                root.loaded = true;
            else
                root.error = FileViewError.toString(err);
        }
        onSaveFailed: err => root.error = qsTr("No se pudo guardar contexts.json: %1").arg(FileViewError.toString(err))
    }

    FileView {
        id: transfer
        property string mode: ""
        printErrors: false
        blockLoading: false
        onLoaded: {
            if (mode !== "import")
                return;
            mode = "";
            const context = Model.importText(text(), root.record.custom);
            if (!context || root.record.custom.length >= 32) {
                root.error = qsTr("El archivo no es un contexto de Cortetsu válido");
                return;
            }
            root.commit(Object.assign({}, root.record, { custom: root.record.custom.concat([context]) }));
            root.notice = qsTr("Contexto «%1» importado").arg(context.name);
        }
        onLoadFailed: err => {
            if (mode === "import")
                root.error = FileViewError.toString(err);
            mode = "";
        }
        onSaved: {
            root.notice = qsTr("Contexto exportado a %1").arg(path);
            mode = "";
        }
        onSaveFailed: err => {
            root.error = FileViewError.toString(err);
            mode = "";
        }
    }

    IpcHandler {
        target: "contexts"
        function list(): string { return JSON.stringify(root.contexts.map(c => ({ id: c.id, name: c.name, active: c.id === root.activeId }))); }
        function active(): string { return root.activeId; }
        function activate(id: string): bool { return root.activate(id); }
        function deactivate(): void { root.deactivate(); }
        function toggle(id: string): void { root.toggle(id); }
    }
}
