pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "../services"
import "../theme"
import "CortetsuWallpaperSearch.js" as WallpaperSearch
import "wallpaper"
import "wallpaper/WallpaperRotation.js" as Rotation

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateRoot: Quickshell.env("XDG_STATE_HOME") || `${home}/.local/state`
    readonly property string currentNamePath: `${stateRoot}/cortetsu/wallpaper/path.txt`
    readonly property string wallsdir: Quickshell.env("CORTETSU_WALLPAPERS_DIR") || CortetsuConfig.wallpaperDirectory.replace(/^~/, home)
    // The wallpaper folder as `realpath` sees it: cortetsu-wallpaper-select
    // writes real paths, and the scan lists the folder under the name it was
    // given. Empty until resolved.
    property string wallsReal: ""
    readonly property string fallback: Quickshell.shellPath("assets/wallpaper.webp")

    property var list: []
    property bool showPreview: false
    readonly property string current: showPreview ? previewPath : actualCurrent
    property string previewPath: ""
    property string actualCurrent: fallback
    property bool previewColourLock: false
    property string previewSchemeJson: ""
    property int previewGeneration: 0
    readonly property string pendingApplyPath: applyState.pendingPath
    readonly property bool applying: pendingApplyPath.length > 0
    property bool applyFailed: false
    property bool applySucceeded: false
    property string applyError: ""
    property string lastApplyPath: ""
    readonly property string applyStatus: applying
        ? "applying"
        : applyFailed
            ? "failed"
            : applySucceeded
                ? "applied"
                : "idle"
    readonly property bool scanning: scan.running
    readonly property string applyStatusPath: applying ? pendingApplyPath : lastApplyPath
    property bool randomApply: false
    // Automatic rotation (W-2): its clock and state live in WallpaperRotation;
    // the change goes through apply() below, like a manual one.
    readonly property var rotation: rotator
    readonly property string rotationStatePath: `${stateRoot}/cortetsu/wallpaper/rotation.json`
    property int applyGeneration: 0

    signal wallpaperApplySucceeded(string path, int generation)
    signal wallpaperApplyFailed(string path, int generation)

    function canonical(path: string): string { return Rotation.canonical(path, wallsdir, wallsReal); }

    function entry(path: string): var {
        const slash = path.lastIndexOf("/");
        const parent = slash < 0 ? "" : path.slice(0, slash);
        const name = slash < 0 ? path : path.slice(slash + 1);
        return { path, parentDir: parent, name, relativePath: path.slice(wallsdir.length + 1) };
    }

    function getCategoryFor(w): string {
        const relative = String(w?.parentDir ?? "").slice(wallsdir.length + 1);
        const slash = relative.indexOf("/");
        return slash < 0 ? relative : relative.slice(0, slash);
    }

    function query(search: string): var {
        const needle = String(search ?? "").trim();
        if (!needle)
            return list;
        return list.filter(w => WallpaperSearch.matches(
            `${w.name} ${w.relativePath}`,
            needle,
            CortetsuConfig.useFuzzyWallpapers
        ));
    }

    // An unchanged directory must not replace the catalog: consumers treat a
    // new list as a new catalog and drop their selection and preview.
    function acceptScan(raw: string): void {
        const paths = raw.split("\n").filter(Boolean).sort();
        if (paths.length === list.length && paths.every((path, index) => path === list[index].path))
            return;
        list = paths.map(path => entry(path));
    }

    function reload(): void {
        if (scan.running)
            return;
        scan.command = ["find", wallsdir, "-type", "f", "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.png", "-o", "-iname", "*.webp", "-o", "-iname", "*.tif", "-o", "-iname", "*.tiff", "-o", "-iname", "*.gif", ")", "-print"];
        scan.running = true;
    }

    function apply(path: string): bool {
        const target = String(path ?? "").trim();
        if (!target || applying || canonical(target) === canonical(actualCurrent))
            return false;
        stopPreview();
        if (wallsReal.length === 0 && !realWalls.running)
            resolveWalls();
        applyGeneration += 1;
        applyState.pendingPath = target;
        randomApply = false;
        applyFailed = false;
        applySucceeded = false;
        applyError = "";
        lastApplyPath = target;
        applyTimeout.restart();
        runSelect(["cortetsu-wallpaper-select", target]);
        return true;
    }

    function applyRandom(): bool {
        if (applying)
            return false;
        stopPreview();
        applyGeneration += 1;
        applyState.pendingPath = actualCurrent;
        randomApply = true;
        applyFailed = false;
        applySucceeded = false;
        applyError = "";
        lastApplyPath = "";
        applyTimeout.restart();
        runSelect(["cortetsu-wallpaper-select", "--random", wallsdir]);
        return true;
    }

    function setRandom(): void { applyRandom(); }

    // Dim steps for the launcher action and `ipc call cortetsu-wallpaper dimStep`.
    readonly property var dimSteps: [0, 20, 40, 60, 80]
    function setDim(percent: int): void {
        CortetsuConfig.wallpaperDim = Math.max(0, Math.min(80, Math.round(percent)));
    }
    function nextDim(): int {
        const next = dimSteps.find(step => step > CortetsuConfig.wallpaperDim);
        return next === undefined ? 0 : next;
    }

    function setWallpaper(path: string): void { apply(path); }

    function cancelApply(): void {
        applyTimeout.stop();
        paletteApply.requestGeneration = -1;
        paletteApply.requestPath = "";
        paletteApply.running = false;
        applyState.pendingPath = "";
        randomApply = false;
        applyFailed = false;
        applySucceeded = false;
        applyError = "";
        lastApplyPath = "";
    }

    function completeApply(path: string, generation: int): void {
        if (!applying || generation !== applyGeneration)
            return;
        applyTimeout.stop();
        paletteApply.requestGeneration = -1;
        paletteApply.requestPath = "";
        applyState.pendingPath = "";
        randomApply = false;
        applyFailed = false;
        applySucceeded = true;
        applyError = "";
        lastApplyPath = path;
        previewColourLock = false;
        wallpaperApplySucceeded(path, generation);
    }

    function readActual(raw: string): void {
        const next = String(raw ?? "").trim() || fallback;
        actualCurrent = next;
        if (!applying)
            return;
        const confirmed = randomApply ? canonical(next) !== canonical(pendingApplyPath) : canonical(next) === canonical(pendingApplyPath);
        if (!confirmed)
            return;
        const generation = applyGeneration;
        lastApplyPath = next;
        if (CortetsuConfig.smartScheme) {
            paletteApply.requestGeneration = generation;
            paletteApply.requestPath = next;
            paletteApply.command = ["cortetsu-apply-wallpaper-colors", next];
            paletteApply.running = true;
            return;
        }
        root.completeApply(next, generation);
    }

    function runSelect(command: var): void {
        // A selection still running after its apply timed out cannot be
        // restarted; the new one runs detached, as the state file exists by then.
        if (selector.running) {
            Quickshell.execDetached(command);
            return;
        }
        selector.requestGeneration = applyGeneration;
        selector.command = command;
        selector.running = true;
    }

    function failApply(detail): void {
        if (!applying)
            return;
        detail = String(detail ?? "");
        const path = pendingApplyPath;
        const generation = applyGeneration;
        paletteApply.requestGeneration = -1;
        paletteApply.requestPath = "";
        paletteApply.running = false;
        applyTimeout.stop();
        applyState.pendingPath = "";
        randomApply = false;
        applyFailed = true;
        applySucceeded = false;
        applyError = detail;
        lastApplyPath = path;
        previewColourLock = false;
        wallpaperApplyFailed(path, generation);
    }

    function preview(path: string): void {
        previewGeneration += 1;
        previewPath = path;
        showPreview = true;
        previewPalette.requestGeneration = previewGeneration;
        previewPalette.command = ["cortetsu-wallpaper-colours", path];
        previewPalette.running = true;
    }

    function stopPreview(): void {
        previewGeneration += 1;
        previewPalette.running = false;
        showPreview = false;
        previewPath = "";
        previewSchemeJson = "";
        previewColourLock = false;
        CortetsuColours.clearPreview();
    }

    Component.onCompleted: reload()
    // Resolved when the folder changes (the preference loads after the
    // singleton exists) and before an apply that finds it unknown.
    onWallsdirChanged: { resolveWalls(); reload(); }

    function resolveWalls(): void {
        wallsReal = "";
        realWalls.command = ["realpath", "--", wallsdir];
        realWalls.running = false;
        realWalls.running = true;
    }

    IpcHandler {
        target: "cortetsu-wallpaper"
        function get(): string { return root.actualCurrent; }
        function set(path: string): void { root.setWallpaper(path); }
        function list(): string { return root.list.map(w => w.path).join("\n"); }
        function random(): void { root.applyRandom(); }
        function dim(percent: int): void { root.setDim(percent); }
        function dimStep(): int { root.setDim(root.nextDim()); return CortetsuConfig.wallpaperDim; }
    }

    WallpaperRotation {
        id: rotator
        interval: CortetsuConfig.wallpaperRotation
        paths: root.list.map(item => root.canonical(item.path))
        wallsdir: root.wallsReal.length > 0 ? root.wallsReal : root.wallsdir
        current: root.canonical(root.actualCurrent)
        fallback: root.fallback
        applier: root
        statePath: root.rotationStatePath
        context: ({
            disabled: !CortetsuConfig.wallpaperEnabled,
            locked: Orbital.locked,
            gameMode: GameMode.enabled,
            fullscreen: CortetsuHypr.anyFullscreen,
            animated: Orbital.anyRunning,
            weather: CortetsuConfig.integrationEnabled("INT-PERS-03")
        })
    }

    QtObject {
        id: applyState
        property string pendingPath: ""
    }

    Timer {
        id: applyTimeout
        // A deadline for the helper, not an animation: a motion token is 0
        // under reduced motion and would fail every selection at once.
        interval: 1920
        repeat: false
        onTriggered: root.failApply()
    }

    FileView {
        id: currentFile
        // False while path.txt did not exist: a missing file is not watched,
        // so the first selection on a fresh HOME would never be seen.
        property bool present: false
        path: root.currentNamePath
        watchChanges: true
        printErrors: false
        onFileChanged: { root.readActual(text()); reload(); }
        onLoaded: { present = true; root.readActual(text()); }
        onLoadFailed: { present = false; root.readActual(root.fallback); }
    }

    Process {
        id: selector
        // The apply this run belongs to: a late exit must not fail a newer one.
        property int requestGeneration: -1
        stderr: StdioCollector { id: selectorStderr }
        onExited: code => { // qmllint disable signal-handler-parameters
            if (code !== 0 && selector.requestGeneration === root.applyGeneration)
                root.failApply(selectorStderr.text.trim() || qsTr("No se pudo seleccionar el fondo"));
            else if (!currentFile.present)
                currentFile.reload();
        }
    }

    Process {
        id: realWalls
        stdout: StdioCollector {
            onStreamFinished: root.wallsReal = text.trim()
        }
    }

    // startup inventory: cortetsu:wallpaper-scan
    Process {
        id: scan
        stdout: StdioCollector {
            onStreamFinished: root.acceptScan(text)
        }
    }

    Process {
        id: previewPalette
        property int requestGeneration: -1
        stdout: StdioCollector {
            onStreamFinished: {
                if (previewPalette.requestGeneration === root.previewGeneration && root.showPreview) {
                    root.previewSchemeJson = text;
                    if (CortetsuConfig.smartScheme)
                        CortetsuColours.load(text, true);
                }
            }
        }
    }

    Process {
        id: paletteApply
        property int requestGeneration: -1
        property string requestPath: ""
        command: []

        stderr: StdioCollector { id: paletteApplyStderr }

        onExited: code => { // qmllint disable signal-handler-parameters
            if (!root.applying
                || paletteApply.requestGeneration !== root.applyGeneration
                || paletteApply.requestPath !== root.actualCurrent)
                return;
            const detail = paletteApplyStderr.text.trim();
            if (code === 0)
                root.completeApply(root.actualCurrent, root.applyGeneration);
            else
                root.failApply(detail || qsTr("No se pudo aplicar el esquema dinámico"));
        }
    }

}
