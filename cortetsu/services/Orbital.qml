pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Client of the Rust playback supervisor (`cortetsu-orbital session`).
// The supervisor owns renderers, per-monitor ownership and orbital.json; this
// singleton only relays requests and mirrors its snapshots. It starts on
// demand (Steam library opened) or when orbital.json asks to restore a
// wallpaper at login, never otherwise.
Singleton {
    id: root

    property var outputs: ({})
    property var diagnostics: ({})
    property var pendingReplays: []
    property var preferences: ({ monitors: {}, previous: {}, favorites: [], collections: {}, playlists: {}, profiles: {}, libraryRoots: [], history: [] })
    property var backends: []
    property var libraryCatalog: null
    property int libraryUsers: 0

    function retainLibrary(): void {
        libraryUsers++;
        ensure();
    }

    function releaseLibrary(): void {
        libraryUsers--;
        if (libraryUsers === 0)
            inspections = ({});
    }
    property var libraryView: {
        try {
            const saved = JSON.parse(libraryViewStore.text());
            if (saved?.version === 1)
                return saved;
        } catch (_) {}
        return ({});
    }

    function saveLibraryView(view: var): void {
        const favoriteTitles = Object.create(null);
        const entries = new Map((libraryCatalog?.entries || []).map(item => [item.location, item.title]));
        for (const path of preferences.favorites || []) {
            const title = entries.get(path) || libraryView.favoriteTitles?.[path];
            if (typeof title === "string" && title)
                favoriteTitles[path] = title.slice(0, 256);
        }
        const saved = Object.assign({ version: 1, favoriteTitles }, view);
        libraryView = saved;
        libraryViewStore.setText(JSON.stringify(saved));
    }
    // Global quality (Calidad), the same for every wallpaper and monitor, as
    // in Wallpaper Engine's settings. Kept in orbital-quality.json, not in
    // orbital.json: older generations read that file with deny_unknown_fields.
    readonly property var qualityPresets: ({
        low: { fps: 15, particles: false, parallax: false },
        medium: { fps: 25, particles: true, parallax: false },
        high: { fps: 30, particles: true, parallax: true },
        ultra: { fps: 60, particles: true, parallax: true }
    })
    readonly property var defaultQuality: ({ version: 1, fps: 30, gpu: "integrated", particles: true, parallax: true,
        pauseOnBattery: true, pauseFullscreen: true, restoreOnStart: true })
    // orbital-quality.json: { version: 1, monitors: { <name>: quality } }.
    // Kept out of orbital.json, which older generations read with
    // deny_unknown_fields.
    readonly property var qualityFile: {
        try {
            const saved = JSON.parse(qualityStore.text());
            if (saved?.version === 1) return saved;
        } catch (_) {}
        return ({ version: 1, monitors: {} });
    }
    // The quality of one monitor, as the dialog and Aplicar use it. Without
    // an entry it starts from that monitor's saved wallpaper, so the first
    // Aceptar does not change how it already plays.
    function qualityFor(monitor: string): var {
        const own = qualityFile.monitors?.[monitor];
        if (own) return Object.assign({}, defaultQuality, own);
        const saved = preferences.monitors?.[monitor];
        const seeded = Object.assign({}, defaultQuality);
        for (const key of Object.keys(defaultQuality))
            if (key !== "version" && saved && typeof saved[key] === typeof defaultQuality[key])
                seeded[key] = saved[key];
        return seeded;
    }
    // The preset whose values match, or "" (custom).
    function qualityPreset(values: var): string {
        return Object.keys(qualityPresets).find(key => Object.keys(qualityPresets[key])
            .every(field => qualityPresets[key][field] === values[field])) ?? "";
    }
    // The renderer fields of a quality over a selection.
    function withQuality(selection: var, values: var): var {
        return Object.assign({}, selection, { fps: values.fps, gpu: values.gpu, particles: values.particles,
            parallax: values.parallax, pauseOnBattery: values.pauseOnBattery,
            pauseFullscreen: values.pauseFullscreen, restoreOnStart: values.restoreOnStart });
    }
    // Saves one monitor's quality and replays it there if it plays a wallpaper.
    function setQuality(monitor: string, values: var): void {
        const fps = Math.round(Number(values.fps));
        const next = {};
        for (const key of Object.keys(defaultQuality))
            if (key !== "version") next[key] = values[key] ?? defaultQuality[key];
        next.fps = fps >= 1 && fps <= 144 ? fps : 30;
        next.gpu = values.gpu === "system" ? "system" : "integrated";
        const monitors = Object.assign({}, qualityFile.monitors || {});
        monitors[monitor] = next;
        qualityStore.setText(JSON.stringify({ version: 1, monitors }));
        const selection = output(monitor).selection;
        if (selection?.location && isRunning(monitor))
            apply(monitor, withQuality(selection, next));
    }
    property int libraryPreviewRevision: 0
    property int previewTicket: 0
    property string previewData: ""
    function requestPreview(location: string): bool {
        previewTicket++;
        previewData = "";
        error = "";
        errorCode = "";
        return send({ op: "preview", location, ticket: previewTicket });
    }
    function clearPreview(): void {
        previewTicket++;
        previewData = "";
        if (available)
            send({ op: "preview-clear" });
    }
    // location -> verdict from the backend: {supported, capabilities | code, message}
    property var inspections: ({})
    property string error: ""
    property string errorCode: ""
    property bool available: false
    property bool steamRequested: false
    property bool favoritesRequested: false
    property string favoriteSelection: ""
    property string requestedMonitor: ""
    property int failures: 0
    // A context that holds animated wallpapers keeps the static cover on
    // every monitor until it is deactivated (CortetsuContexts owns it).
    readonly property bool hold: CortetsuContexts.orbitalHold
    // The theme colours taken from an animated wallpaper's preview.
    // "" | "busy" | "applied" | "refused" (Smart scheme off or a manual
    // scheme chosen) | "error". The colour daemon keeps them while the
    // renderer runs and returns to the static wallpaper's when it stops.
    property string colourState: ""
    property string colourError: ""
    // The preview the state above belongs to: another wallpaper's panel
    // must not show this one's result.
    property string colourPreview: ""
    function adoptColours(preview: string): bool {
        if (colourProcess.running || !preview)
            return false;
        colourPreview = preview;
        colourState = "busy";
        colourError = "";
        colourProcess.command = ["cortetsu-apply-wallpaper-colors", preview];
        colourProcess.running = true;
        return true;
    }
    readonly property string contextProfileId: CortetsuContexts.activeId
    readonly property var contextProfiles: CortetsuContexts.orbitalProfiles
    readonly property var contextOverrides: CortetsuContexts.orbitalOverrides
    readonly property int contextRevision: CortetsuContexts.record.wallpaperRevision
    onContextRevisionChanged: scheduleContext()
    onHoldChanged: scheduleContext()
    onContextProfileIdChanged: scheduleContext()
    onContextProfilesChanged: scheduleContext()
    onContextOverridesChanged: scheduleContext()

    function scheduleContext(): void {
        if (available || Object.keys(contextProfiles ?? {}).length)
            Qt.callLater(syncContext);
    }

    function syncContext(): void {
        if (available)
            heartbeat();
        else if (Object.keys(contextProfiles ?? {}).length)
            ensure();
    }

    // Fed by shell.qml from the session lock (Lock.lockReady). While locked
    // nobody sees the wallpaper, so the supervisor stops the renderers.
    property bool locked: false
    // Do not wait for the next interval: unlocking must bring the wallpaper
    // back and locking must free the GPU at once.
    onLockedChanged: if (available) Qt.callLater(heartbeat)

    // Why a monitor keeps its still wallpaper, all of it: unlocking during a
    // game says that the game still holds it.
    readonly property var pauseNames: ({
        "monitor-off": qsTr("pantalla apagada"), locked: qsTr("bloqueo"), battery: qsTr("batería"),
        game: qsTr("modo juego"), context: qsTr("contexto"), resume: qsTr("vuelta de la suspensión")
    })
    function pauseText(monitor: string): string {
        const state = output(monitor);
        const names = (state.pauseReasons ?? [state.pauseReason]).map(reason => pauseNames[reason]).filter(Boolean);
        return names.length > 0 ? qsTr("Pausado por %1").arg(names.join(", ")) : qsTr("En pausa");
    }

    readonly property bool game: GameMode.enabled
    onGameChanged: if (available) Qt.callLater(heartbeat)
    function heartbeat(): void {
        send({ op: "heartbeat", battery: CortetsuPower.onBattery, hold, locked, game,
            context: { id: contextProfileId, revision: contextRevision, profiles: contextProfiles, overrides: contextOverrides } });
    }
    readonly property string statePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/orbital.json`

    function output(monitor: string): var { return outputs[monitor] || {}; }
    function activeOn(monitor: string): bool { return output(monitor).state === "active"; }
    // Owns the screen: starting, playing or paused (a paused frame still covers it).
    readonly property var runningStates: ["preparing", "applying", "active", "paused"]
    function isRunning(monitor: string): bool { return runningStates.includes(output(monitor).state); }
    readonly property bool anyRunning: Object.values(outputs).some(o => runningStates.includes(o?.state))

    function ensure(): void {
        if (worker.running || restartTimer.running) return;
        failures = 0;
        worker.running = true;
    }
    function send(message: var): bool {
        if (!available) {
            error = qsTr("El supervisor de Orbital no está disponible.");
            errorCode = "unavailable";
            return false;
        }
        worker.write(JSON.stringify(message) + "\n");
        return true;
    }
    // Back to the static wallpaper on `monitor`: the one route for the panel's
    // Detener buttons, Ajustes and `qs ipc call orbital stop`. False when the
    // supervisor does not know the monitor or it already shows the static one.
    function stop(monitor: string): bool {
        const phase = output(monitor).state;
        if (!phase || phase === "stopped")
            return false;
        error = "";
        errorCode = "";
        return send({ op: "stop", monitor });
    }
    function apply(monitor: string, selection: var): bool {
        error = "";
        errorCode = "";
        return send({ op: "apply", monitor, selection });
    }
    function inspect(location: string): void {
        if (location && available) send({ op: "inspect", location });
    }
    function requestSteam(monitor = "", favorites = false, selection = ""): void {
        requestedMonitor = monitor;
        favoritesRequested = favorites;
        favoriteSelection = selection;
        steamRequested = true;
        ensure();
    }
    function takeSteamRequest(): bool {
        const requested = steamRequested;
        steamRequested = false;
        return requested;
    }

    function consume(line: string): void {
        let message;
        try {
            message = JSON.parse(line);
        } catch (_) {
            error = qsTr("Respuesta no válida del supervisor.");
            return;
        }
        if (message.event === "error") {
            error = message.message;
            errorCode = message.code || "";
        } else if (message.event === "context-manual") {
            CortetsuContexts.overrideOrbitalProfile(message.id, message.revision, message.monitor);
        } else if (message.event === "diagnostics") {
            const next = Object.assign({}, diagnostics);
            next[message.monitor] = message;
            diagnostics = next;
        } else if (message.event === "preview") {
            if (message.ticket === previewTicket)
                previewData = "file://" + message.path.split("/").map(encodeURIComponent).join("/");
        } else if (message.event === "profile-import" || message.event === "profile-export") {
            error = "";
            errorCode = "";
            const notice = message.event === "profile-import" ? qsTr("Perfil importado: %1") : qsTr("Perfil exportado: %1");
            CortetsuToaster.toast(qsTr("Orbital"), notice.arg(message.name), "bookmark");
        } else if (message.event === "inspection" && libraryUsers > 0) {
            const next = Object.assign({}, inspections);
            next[message.location] = Object.assign({ available: message.available }, message.verdict);
            inspections = next;
        } else if (message.event === "snapshot") {
            available = true;
            outputs = message.outputs;
            preferences = message.preferences;
            backends = message.backends || [];
            // Replays asked for before the supervisor answered.
            const queued = root.pendingReplays;
            root.pendingReplays = [];
            for (const item of queued)
                root.apply(item.monitor, item.selection);
        }
    }

    FileView {
        id: qualityStore
        path: root.statePath.replace(/orbital\.json$/, "orbital-quality.json")
        blockLoading: true
        blockWrites: true
        watchChanges: false
        printErrors: false
        onSaveFailed: reason => {
            root.error = qsTr("No se pudo guardar la calidad de Orbital: %1").arg(FileViewError.toString(reason));
            root.errorCode = "persist";
        }
    }
    FileView {
        id: libraryViewStore
        path: root.statePath.replace(/orbital\.json$/, "orbital-library-view.json")
        blockLoading: true
        blockWrites: true
        watchChanges: false
        printErrors: false
        onSaveFailed: reason => {
            root.error = qsTr("No se pudo guardar la vista de Orbital: %1").arg(FileViewError.toString(reason));
            root.errorCode = "persist";
        }
    }

    // Before the supervisor runs, orbital.json still feeds library folders and
    // decides whether a login restore is due.
    FileView {
        path: root.statePath
        printErrors: false
        onLoaded: {
            let saved;
            try { saved = JSON.parse(text()); } catch (_) { return; }
            if (!root.available) root.preferences = Object.assign({}, root.preferences, saved);
            const monitors = Object.values(saved.monitors || {});
            if (monitors.some(s => s.restoreOnStart !== false)) root.ensure();
        }
    }

    // startup inventory: cortetsu:orbital-colours (on request only)
    Process {
        id: colourProcess
        stderr: StdioCollector { id: colourDiagnostics }
        onExited: code => {
            root.colourState = code === 0 ? "applied" : code === 3 ? "refused" : "error";
            root.colourError = code === 0 || code === 3 ? "" : colourDiagnostics.text.trim().slice(-400);
        }
    }

    // startup inventory: cortetsu:orbital-supervisor (Steam library or saved restore)
    Process {
        id: worker
        command: [Quickshell.env("HOME") + "/.local/bin/cortetsu-orbital", "session"]
        stdinEnabled: true
        stdout: SplitParser { onRead: data => root.consume(data) }
        stderr: StdioCollector { id: diagnostics }
        onExited: (code, status) => {
            root.available = false;
            root.outputs = ({});
            root.diagnostics = ({});
            root.inspections = ({});
            if (code === 0) {
                if (root.libraryUsers > 0 || Object.keys(root.contextProfiles ?? {}).length)
                    Qt.callLater(root.ensure);
                return;
            }
            root.failures += 1;
            root.error = diagnostics.text.trim() || qsTr("Orbital se cerró de forma inesperada.");
            root.errorCode = "supervisor";
            // Renderers die with the supervisor and the static wallpaper stays.
            // Two retries cover a reload racing the previous instance's lock.
            if (root.failures <= 2) restartTimer.start();
            else root.error += "\n" + qsTr("Se conserva el fondo estático; Orbital no se reiniciará solo.");
        }
    }
    Timer {
        id: restartTimer
        interval: 2000
        onTriggered: worker.running = true
    }
    Timer {
        interval: 5000
        repeat: true
        running: root.available
        triggeredOnStart: true
        onTriggered: root.heartbeat()
    }

    Timer {
        interval: 15000
        running: root.available && root.libraryUsers === 0
            && Object.keys(root.contextProfiles ?? {}).length === 0
            && Object.keys(root.preferences.monitors || {}).length === 0
            && Object.values(root.outputs).every(output => ["stopped", "error"].includes(output.state))
        onTriggered: root.send({ op: "idle-exit" })
    }

    // Scripted QA, the same actions as the panel: what a monitor shows, and
    // replay its saved animated wallpaper with the battery pause on or off.
    IpcHandler {
        target: "orbital"
        function state(monitor: string): string { return JSON.stringify(root.output(monitor)); }
        // Play on `monitor` what `source` has saved (as choosing it there in
        // the panel would).
        function copy(source: string, monitor: string): bool {
            const saved = root.preferences.monitors?.[source];
            if (!saved?.location)
                return false;
            root.ensure();
            return root.apply(monitor, Object.assign({}, saved));
        }
        // Same route as the Detener buttons; false if there is nothing to stop.
        function stop(monitor: string): bool { return root.stop(monitor); }
        function replay(monitor: string, pauseOnBattery: bool): bool {
            const saved = root.preferences.monitors?.[monitor];
            if (!saved?.location)
                return false;
            const selection = Object.assign({}, saved, { pauseOnBattery });
            if (!root.available) {
                // The supervisor starts on demand: run it, apply on its first snapshot.
                root.pendingReplays = [...root.pendingReplays, { monitor, selection }];
                root.ensure();
                return true;
            }
            return root.apply(monitor, selection);
        }
    }
}
