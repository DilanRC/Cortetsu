pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules"
import "ContextModel.js" as Model
import "Reading.js" as Reading
import "../modules/CarryOver.js" as CarryOver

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
//   scene     the step its scene made on the desktop, to take it back
//   output    the audio output it chose and the one there was
//   leaving   the scene and the output the one that left is still giving back
//   going     the context a change was under way to, "" once it is over
// What takes a change back is on disk before the change is made. So a cut can
// always be undone, and writing the file again never does anything else.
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

    // How the last activation went (Reading.js) and which one it is: whatever
    // answers to an older one is dropped.
    property int epoch: 0
    property var operation: null
    readonly property bool settling: !Reading.ended(operation)
    function situation(): string {
        return !active ? "" : Model.situation(operation?.state ?? "applied", Object.keys(record.applied).some(key => observed(key) !== record.applied[key]));
    }
    function mark(event: string, reason = ""): void { operation = Reading.step(operation, epoch, event, reason); }

    // Deactivate, then activate: switching contexts never stacks two
    // snapshots, and the second context starts from the user's own values.
    // `byRule`: asked by a rule, which neither pauses nor resumes the
    // automatic change.
    // In order: what cannot work is refused before anything moves; the theme
    // before what it brings with it; the scene; and once that is on disk, what
    // other programs answer for. Those are looked at again when they have had
    // time (settle).
    function activate(id: string, automatic = false, byRule = false): bool {
        const context = contexts.find(c => c.id === id);
        if (!context || !loaded)
            return false;
        waiting = null;
        if (context.scene) {
            scenesUsed = true;
            DesktopScenes.lookBack();
            const ready = DesktopScenes.prepare(context.scene);
            if (ready.reason === "loading") {
                waiting = { id, automatic, byRule };
                return true;
            }
            if (ready.reason) {
                error = ({ missing: qsTr("La escena de «%1» ya no está; no se cambió nada"),
                    trial: qsTr("Hay una escena a prueba; termínala antes de activar «%1». No se cambió nada"),
                    blocked: `${qsTr("«%1» no se activó.")} ${DesktopScenes.blockedText}`,
                    choose: qsTr("«%1» necesita saber qué monitor es cada uno: prueba su escena en Ajustes → Widgets → Escenas. No se cambió nada") })[ready.reason].arg(context.name);
                DecisionLog.add("context", id, "scene", "failed", ready.reason);
                CortetsuToaster.toast(qsTr("Contexto"), error, "warning");
                return false;
            }
        }
        // Nothing of the one there is moves until the disk takes the change.
        if (record.active.length > 0 && !secure(Object.assign({}, record, { going: id })))
            return refused(context, false);
        error = "";
        // Notifications and game mode answer asynchronously: what deactivate
        // just asked for counts as current, or a second context wanting the
        // same value would think it is already there.
        const left = record.active.length > 0;
        const pending = left ? deactivate(false, true) : ({});
        const settings = Object.assign({}, context.settings);
        // Gaming asks for performance with the charger only: on battery the
        // power supply is the limit and the game lasts less.
        if (context.builtin && settings.powerProfile === "performance" && CortetsuPower.onBattery)
            delete settings.powerProfile;
        const current = Object.assign(currentValues(Object.keys(settings)), pending);
        const step = Model.plan(settings, current, ownedDomains());
        const now = {}, later = {};
        for (const key of Object.keys(step.apply))
            (context.scene && keys[key].effect ? later : now)[key] = step.apply[key];
        if (!secure(Object.assign({}, record, { active: id, going: id, applied: step.apply, restore: step.restore, skipped: step.skipped, scene: null, output: null,
            automatic, manualOverride: byRule ? record.manualOverride : !automatic, wallpaperOverrides: [], wallpaperRevision: nextWallpaperRevision() }))) {
            if (left) {
                commit(Object.assign({}, record, idle(), { manualOverride: record.manualOverride }));
                advance();
            }
            return refused(context, left);
        }
        epoch++;
        operation = Reading.begin(epoch, "context", id);
        writeAll(now);
        failures = [];
        notice = "";
        asked = ({});
        for (const key of step.skipped)
            DecisionLog.add("context", id, key, "skipped", "owned", settings[key]);
        note(id, now);
        stage = { epoch, id, scene: context.scene, output: context.output, effects: later };
        advance();
        return true;
    }
    function refused(context: var, left: bool): bool {
        error = (left ? qsTr("No se pudo guardar cómo volver de «%1»: no se activó, y volvió lo que había") : qsTr("No se pudo guardar cómo volver de «%1»: no se activó. No se cambió nada")).arg(context.name);
        DecisionLog.add("context", context.id, "", "failed", "unsaved");
        CortetsuToaster.toast(qsTr("Contexto"), error, "error");
        return false;
    }
    // A record with no context on.
    function idle(): var {
        return { active: "", going: "", applied: ({}), restore: ({}), skipped: [], scene: null, output: null, automatic: false, wallpaperOverrides: [], wallpaperRevision: nextWallpaperRevision() };
    }
    function note(id: string, values: var): void {
        const wanted = Object.assign({}, asked);
        for (const key of Object.keys(values)) {
            wanted[key] = true;
            DecisionLog.add("context", id, key, settled(key) ? "asked" : "applied", "", values[key]);
        }
        asked = wanted;
    }

    // Asked for before the scenes had been read.
    property var waiting: null
    // Naming the scenes reads their library: only once a context needs them.
    property bool scenesUsed: false
    Connections {
        target: root.scenesUsed ? DesktopScenes : null
        function onStateChanged(): void {
            const asked = root.waiting;
            if (DesktopScenes.state === "loading")
                return;
            if (asked)
                root.activate(asked.id, asked.automatic, asked.byRule);
            else
                root.advance();
        }
        function onFinished(number: int, ok: bool, reason: string): void { root.sceneEnded(ok); }
        // Later: what was missing may be about to be written.
        function onBlockedChanged(): void {
            if (DesktopScenes.blocked)
                return;
            root.sceneKept = false;
            Qt.callLater(root.advance);
        }
    }

    // The scene is one change at a time and takes two writes: first what the
    // context that left has to take back, then the scene of the one coming.
    property var stage: null
    readonly property var sceneBack: record.leaving?.scene ?? null
    function leave(changes: var): var {
        const left = Object.assign({ scene: null, output: null }, record.leaving ?? {}, changes);
        return left.scene || left.output ? left : null;
    }
    function gaveBack(name: string): void { commit(Object.assign({}, record, { leaving: leave({ [name]: null }) })); }
    // Which of the two is under way: "", "back", "apply".
    property string sceneTurn: ""
    property int sceneEpoch: 0
    // The scene could not go back yet, and it was said.
    property bool sceneKept: false
    function advance(): void {
        if (sceneTurn !== "" || (sceneBack || stage?.scene) && DesktopScenes.busy)
            return;
        if (sceneBack) {
            if (DesktopScenes.state === "loading" || !CortetsuConfig.loaded)
                return;
            if (DesktopScenes.holds(sceneBack)) {
                sceneTurn = "back";
                if (DesktopScenes.takeBack(sceneBack))
                    return;
                sceneTurn = "";
                if (DesktopScenes.busy)
                    return;
            }
            // Still owed: what comes without a scene need not wait for it.
            if (!DesktopScenes.holds(sceneBack) || !DesktopScenes.blocked)
                gaveBack("scene");
            else if (!sceneKept) {
                sceneKept = true;
                DecisionLog.add("context", "", "scene", "failed", DesktopScenes.blocked);
                CortetsuToaster.toast(qsTr("Contexto"), `${qsTr("La escena sigue puesta y volverá cuando se pueda.")} ${DesktopScenes.blockedText}`, "warning");
            }
        }
        if (!stage)
            return;
        if (!stage.scene) {
            complete();
            return;
        }
        sceneTurn = "apply";
        sceneEpoch = stage.epoch;
        // The monitors are looked at again here, with the change about to go.
        if (!DesktopScenes.applyNow(stage.scene)) {
            sceneTurn = "";
            sceneFailed("choose");
        }
    }
    function sceneEnded(ok: bool): void {
        const turn = sceneTurn;
        sceneTurn = "";
        if (turn === "back") {
            if (!ok)
                DecisionLog.add("context", "", "scene", "failed", "unconfirmed");
            gaveBack("scene");
        }
        if (turn === "apply") {
            // It was there already: whoever put it is who takes it back.
            const step = ok && DesktopScenes.outcome?.reason !== "already" ? DesktopScenes.lastApplied : null;
            if (stage?.epoch !== sceneEpoch) {
                // Another context was asked for meanwhile.
                if (step)
                    commit(Object.assign({}, record, { leaving: leave({ scene: Model.cleanScene(step) }) }));
            } else if (!ok) {
                sceneFailed("unconfirmed");
                return;
            } else {
                stage.scene = "";
                DecisionLog.add("context", stage.id, "scene", "applied", "");
                commit(Object.assign({}, record, { scene: step ? Model.cleanScene(step) : null }));
            }
        }
        advance();
    }
    // A context without its scene is not that context: what it had written
    // goes back, and nothing else is asked for.
    function sceneFailed(reason: string): void {
        const { id, effects, again } = stage;
        const name = active?.name ?? "";
        stage = null;
        DecisionLog.add("context", id, "scene", "failed", reason);
        if (again) {
            failures = failures.concat(["scene"]);
            return;
        }
        const applied = Object.assign({}, record.applied);
        for (const key of Object.keys(effects))
            delete applied[key];
        record = Object.assign({}, record, { applied });
        mark("failed", reason);
        deactivate(false);
        error = qsTr("No se pudo colocar la escena de «%1»; no se activó y volvió lo que había").arg(name);
        notice = "";
        CortetsuToaster.toast(qsTr("Contexto"), error, "error");
    }
    // The scene is there, or there is none: the rest.
    function complete(): void {
        const { id, output, effects } = stage;
        stage = null;
        const context = contexts.find(c => c.id === id);
        writeAll(effects);
        note(id, effects);
        const unsent = output ? sendTo(id, output) : "";
        const lines = [record.skipped.length > 0 ? qsTr("%1 activo. La automatización conserva: %2").arg(context.name).arg(record.skipped.map(Model.describe).join(", "))
            : qsTr("%1 activo").arg(context.name)];
        if (unsent)
            lines.push(unsent === "missing" ? qsTr("Su salida de audio no está conectada: se queda la que hay") : qsTr("No se pudo guardar cómo volver a tu salida de audio: se queda la que hay"));
        commit(Object.assign({}, record, { going: "" }));
        notice = lines.join(". ");
        CortetsuToaster.toast(qsTr("Contexto"), notice, context.icon);
        mark("accepted");
        if (unsent)
            failures = failures.concat(["output"]);
        if (!output && !Object.keys(record.applied).some(settled))
            mark("applied");
        settle.restart();
    }

    // "" when it was asked for, or why it was not.
    function sendTo(id: string, name: string): string {
        const node = CortetsuAudio.sinks.find(item => item.name === name);
        // What leaving the one before asked for may not have been answered yet.
        const before = record.output?.before ?? record.leaving?.output?.before ?? (CortetsuAudio.sink?.name ?? "");
        const why = !node ? "missing" : secure(Object.assign({}, record, { output: Model.cleanOutput({ before, after: name }), leaving: leave({ output: null }) })) ? "" : "unsaved";
        DecisionLog.add("context", id, "output", why ? "failed" : "asked", why);
        if (!why)
            CortetsuAudio.setAudioSink(node);
        return why;
    }
    // Settings of the active context whose owner did not do what was asked.
    property var failures: []
    // What this activation asked for and nobody has asked against since.
    property var asked: ({})
    // Those whose owner answers later.
    function settled(key: string): bool { return ["dnd", "gameMode", "powerProfile"].includes(key); }
    function observed(key: string): var { return key === "gameMode" ? GameMode.enabled : read(key); }
    function retry(key: string): void {
        if (key === "output" && failures.includes(key) && active?.output) {
            if (!sendTo(activeId, active.output)) {
                failures = failures.filter(item => item !== key);
                settle.restart();
            }
            return;
        }
        if (key === "scene" && failures.includes(key) && active?.scene && !stage) {
            failures = failures.filter(item => item !== key);
            scenesUsed = true;
            stage = { epoch, id: activeId, scene: active.scene, output: "", effects: ({}), again: true };
            advance();
            return;
        }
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
            if (root.record.leaving?.output) {
                DecisionLog.add("context", "", "output", "failed", "unconfirmed");
                root.gaveBack("output");
            }
            const late = Object.keys(root.record.applied).filter(key => root.settled(key) && !root.failures.includes(key)
                && root.observed(key) !== root.record.applied[key] && root.asked[key] === true);
            // Still on the one there was: any other is somebody's choice.
            const output = root.record.output;
            if (output && output.before !== output.after && !root.failures.includes("output") && CortetsuAudio.sink?.name === output.before)
                late.push("output");
            if (root.record.going && !root.stage)
                late.push(...root.cutShort());
            root.mark(late.length + root.failures.length > 0 ? "partial" : "applied");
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
        // Asked for and never got to: there is nothing of it to give back.
        const held = Object.assign({}, record.applied);
        for (const key of Object.keys(stage?.effects ?? {}))
            delete held[key];
        stage = null;
        waiting = null;
        const current = currentValues(Object.keys(held));
        // Asked for a moment ago and not answered yet: it is on its way.
        for (const key of Object.keys(held))
            if (settling && settled(key) && asked[key] === true)
                current[key] = held[key];
        if (!switching)
            mark("cancelled");
        const back = Model.undo(held, record.restore, current);
        const kept = Object.keys(held).filter(key => key in record.restore && current[key] !== held[key] && !failures.includes(key) && key !== "orbitalHold");
        const name = active?.name ?? "";
        const id = record.active;
        settle.stop();
        failures = [];
        writeAll(back);
        for (const key of Object.keys(back))
            DecisionLog.add("context", id, key, "restored", "");
        for (const key of kept)
            DecisionLog.add("context", id, key, "skipped", "changed");
        const output = record.output;
        let asking = null;
        if (output && output.before !== output.after) {
            const node = CortetsuAudio.sinks.find(item => item.name === output.before);
            // Still on the one before: the change was asked for and not answered.
            const ours = [output.before, output.after].includes(CortetsuAudio.sink?.name);
            if (node && ours) {
                CortetsuAudio.setAudioSink(node);
                asking = output;
                outputAsked = true;
            }
            DecisionLog.add("context", id, "output", node && ours ? "restored" : "skipped", node && ours ? "" : ours ? "missing" : "changed");
        }
        if (record.scene)
            scenesUsed = true;
        record = Object.assign({}, record, { scene: null, output: null, leaving: leave(Object.assign(record.scene ? { scene: record.scene } : {}, asking ? { output: asking } : {})) });
        if (switching)
            return back;
        commit(Object.assign({}, record, idle(), { manualOverride: manual || manualOverride }));
        if (record.leaving?.output)
            settle.restart();
        notice = qsTr("%1 desactivado; se restauraron %2 ajustes").arg(name).arg(Object.keys(back).length)
            + (kept.length > 0 ? qsTr(". Se queda lo que cambiaste: %1").arg(kept.map(Model.describe).join(", ")) : "");
        advance();
        return back;
    }

    // The charger came back with a context that wants performance: the AC and
    // battery service has just set its own profile, so this asks after it.
    function boost(): void {
        if (active?.settings.powerProfile !== "performance" || CortetsuPower.onBattery
                || ownedByAutomation("powerProfile") || CortetsuPower.profile === "performance")
            return;
        const before = CortetsuPower.profile;
        if (secure(Object.assign({}, record, { applied: Object.assign({}, record.applied, { powerProfile: "performance" }),
            restore: Object.assign({}, record.restore, { powerProfile: before }) })))
            CortetsuPower.setProfile("performance");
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

    // What an older generation let go of: only what is still as the context
    // left it. Nothing of it is moved without asking, and a private mode that
    // nobody can account for stays on.
    readonly property KeptCopy keptCopy: KeptCopy { name: "contexts" }
    readonly property var leftover: {
        const left = record.leftover;
        if (!left || record.active || !CortetsuConfig.loaded)
            return [];
        return Object.keys(left.applied).filter(key => read(key) === left.applied[key] && left.restore[key] !== left.applied[key]);
    }
    readonly property string leftoverName: contexts.find(item => item.id === record.leftover?.id)?.name ?? ""
    function giveBackLeftover(): void {
        const back = {};
        for (const key of leftover)
            back[key] = record.leftover.restore[key];
        for (const key of Object.keys(back))
            DecisionLog.add("context", record.leftover.id, key, "restored", "");
        writeAll(back);
        keepLeftover();
    }
    function keepLeftover(): void { commit(Object.assign({}, record, { leftover: null })); }
    readonly property bool ready: loaded && CortetsuConfig.loaded
    onReadyChanged: {
        if (ready && sceneBack && scenesUsed)
            Qt.callLater(advance);
        // With another one on it waits: it is asked once that one is off.
        if (!ready || !record.leftover || record.active)
            return;
        // Changed since, or put back already: there is nothing to ask.
        if (leftover.length === 0)
            keepLeftover();
        else
            CortetsuToaster.toast(qsTr("Contexto"), qsTr("«%1» dejó ajustes puestos en la versión anterior. Revísalos en Ajustes → Contextos").arg(leftoverName), "tune");
    }

    function commit(next: var): void {
        record = next;
        loaded = true;
        store.write(serialize(next));
    }
    function serialize(value: var): string { return JSON.stringify(value, null, 2) + "\n"; }
    // The same, for what has to be there before going on. If the disk does not
    // take it nothing was said.
    property bool securing: false
    function secure(next: var): bool {
        const before = record;
        securing = true;
        commit(next);
        const ok = store.flush();
        if (!ok)
            record = before;
        securing = false;
        return ok;
    }
    // What is so and the file does not say. Only the file is written again.
    // Trying again does not take it back: only having it on disk does.
    property string saveProblem: ""
    readonly property bool unsaved: loaded && saveProblem !== "" && (changedOutside || serialize(record) !== store.base)
    readonly property bool saving: store.busy
    readonly property bool changedOutside: saveProblem === "conflict"
    onUnsavedChanged: if (unsaved && !securing) CortetsuToaster.toast(qsTr("Contexto"), qsTr("Falta guardar el estado de los contextos. Ajustes → Contextos lo vuelve a intentar"), "warning")
    function saveAgain(): void {
        if (unsaved && changedOutside)
            store.reread();
        else if (unsaved)
            store.write(serialize(record));
    }
    // How one thing the active context asked for stands: "unapplied",
    // "applied", "unsaved" or "conflict" (somebody changed it since).
    function standing(key: string): string {
        const due = stage && (key === "scene" && stage.scene || key === "output" && stage.output || key in stage.effects);
        if (due || failures.includes(key))
            return "unapplied";
        const ours = key === "scene" ? DesktopScenes.holds(record.scene) : key === "output" ? CortetsuAudio.sink?.name === record.output?.after : observed(key) === record.applied[key];
        return ours ? unsaved ? "unsaved" : "applied" : settling && (key === "output" || settled(key) && asked[key] === true) ? "unapplied" : "conflict";
    }

    function standingLabel(key: string): string { return Model.standing(standing(key)); }

    // The shell went away in the middle of a change. What did happen is looked
    // at, not done again: what is missing can be asked for.
    function resumeCut(): void {
        if (record.leaving?.scene) {
            scenesUsed = true;
            advance();
        }
        if (record.leaving?.output) {
            settle.restart();
            outputAnswered();
        }
        if (record.going && record.going !== record.active)
            commit(Object.assign({}, record, { going: "" }));
        if (!record.going)
            return;
        scenesUsed = scenesUsed || !!active?.scene;
        epoch++;
        operation = Reading.begin(epoch, "context", activeId);
        mark("accepted");
        const wanted = {};
        for (const key of Object.keys(record.applied))
            wanted[key] = true;
        asked = wanted;
        settle.restart();
    }
    function cutShort(): var {
        const late = [];
        const step = active?.scene && !record.scene && DesktopScenes.lastApplied?.id === active.scene ? Model.cleanScene(DesktopScenes.lastApplied) : record.scene;
        if (active?.scene && !step && DesktopScenes.library.local.applied.id !== active.scene)
            late.push("scene");
        if (active?.output && !record.output && CortetsuAudio.sink?.name !== active.output)
            late.push("output");
        commit(Object.assign({}, record, { going: "", scene: step }));
        return late;
    }
    Connections {
        target: root.record.leaving?.output ? CortetsuAudio : null
        function onSinkChanged(): void { root.outputAnswered(); }
    }
    function outputAnswered(): void {
        const left = record.leaving?.output, now = CortetsuAudio.sink?.name;
        if (left && now && now !== left.after)
            gaveBack("output");
        else if (left && now && !outputAsked) {
            // Asked for by the shell that went away, and never answered.
            outputAsked = true;
            const node = CortetsuAudio.sinks.find(item => item.name === left.before);
            if (node)
                CortetsuAudio.setAudioSink(node);
        }
    }
    property bool outputAsked: false

    GuardedFile {
        id: store
        path: root.statePath
        onOpened: reason => {
            if (root.loaded) {
                // The user said so: what there is goes over what somebody wrote.
                Qt.callLater(() => write(root.serialize(root.record)));
                return;
            }
            if (reason) {
                root.error = qsTr("contexts.json no se pudo leer; no se modificará hasta que cambies un contexto");
                return;
            }
            if (missing) {
                root.loaded = true;
                return;
            }
            const raw = base;
            let data = null, whole = null;
            try {
                data = JSON.parse(raw);
                // Without `scene` it was an older generation that wrote it last.
                whole = data?.version === 1 && !("scene" in data) ? CarryOver.contexts(data, keptCopy.recall()) : data;
            } catch (damaged) {}
            const parsed = Model.parseState(whole === data ? raw : JSON.stringify(whole));
            if (parsed === null) {
                root.error = qsTr("contexts.json no se pudo leer; no se modificará hasta que cambies un contexto");
                return;
            }
            root.record = parsed;
            root.loaded = true;
            if (whole !== data)
                Qt.callLater(() => root.commit(root.record));
            else
                Qt.callLater(() => root.keptCopy.keep(raw));
            Qt.callLater(root.resumeCut);
        }
        onSaved: text => {
            root.saveProblem = "";
            root.keptCopy.keep(text);
        }
        onRefused: reason => root.saveProblem = reason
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

    // A scene that was being written when the shell went away. Only the file
    // that says so is looked at here; the library waits until it is needed.
    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/scene-step.json`
        printErrors: false
        watchChanges: false
        // Anything but the {} of when nothing is under way.
        onLoaded: if (text().replace(/\s/g, "") !== "{}") DesktopScenes.resume()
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
