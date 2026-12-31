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
import "wallpaper/WallpaperLists.js" as Lists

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

    // Asked again while it read: the folder may be another one by now (the
    // preference loads after the first scan starts).
    property bool scanAgain: false
    function reload(): void {
        if (scan.running) {
            scanAgain = true;
            return;
        }
        scanAgain = false;
        scan.command = ["find", wallsdir, "-type", "f", "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.png", "-o", "-iname", "*.webp", "-o", "-iname", "*.tif", "-o", "-iname", "*.tiff", "-o", "-iname", "*.gif", ")", "-print"];
        scan.running = true;
    }

    // Who chose the wallpaper on screen: a person, the rotation or the weather.
    // One that arrived by another way (the command line) was a person's.
    property var choice: Lists.parseChoice("")
    property bool choiceLoaded: false
    property var pendingChoice: null
    readonly property string chosenBy: choice.path === actualCurrent ? choice.by : "person"
    function setChoice(next: var): void {
        choice = next;
        choiceFile.setText(JSON.stringify(next));
    }
    function markSky(sky: string): void { setChoice(Object.assign({}, choice, { sky })); }
    // Turning the weather on is asking for its wallpaper now.
    function forgetChoice(): void { setChoice(Lists.parseChoice("")); }

    // Labels and exclusions of the rotation, and the list in use.
    property var lists: Lists.parse("").lists
    property string listsState: "loading"
    readonly property bool listsWritable: listsState === "ok"
    readonly property var listOptions: Lists.options(list.map(item => item.path), wallsdir, lists)
    function listLabel(id: string): string {
        return !id ? qsTr("Toda la carpeta") : id.startsWith("folder:") ? qsTr("Carpeta %1").arg(id.slice(7)) : qsTr("Etiqueta %1").arg(id.slice(6));
    }
    // A screen can have a list of its own (Ajustes → Pantallas); without one,
    // or with nothing left in it, it shows the general wallpaper. Only while
    // the rotation is on, as the general list.
    property var picks: ({})
    property bool picksLoaded: false
    // Images that did not load, until the next start.
    property var broken: []
    readonly property var ownLists: {
        const out = {};
        if (picksLoaded && listsState === "ok" && rotator.enabled)
            for (const key of Object.keys(CortetsuConfig.screens ?? {})) {
                const own = CortetsuConfig.screens[key].overrides["wallpaper.list"];
                if (own !== undefined)
                    out[key] = own;
            }
        return out;
    }
    onOwnListsChanged: Qt.callLater(turnScreens, false)
    onListsChanged: Qt.callLater(turnScreens, false)
    onListChanged: Qt.callLater(turnScreens, false)
    function turnScreens(due: bool): void {
        // Until the folder is read, each screen keeps what it last showed.
        if (Object.keys(ownLists).length === 0 || list.length === 0)
            return;
        const seconds = Rotation.intervalSeconds(CortetsuConfig.wallpaperRotation), now = rotator.now();
        const all = Rotation.pool(rotator.paths, rotator.wallsdir).filter(path => !broken.includes(path));
        const next = Lists.turn(ownLists, picks, id => Lists.select(all, rotator.wallsdir, lists, id),
            (images, played, shown) => Rotation.pick(images, played, shown, null), at => due && now - at >= seconds, now);
        if (JSON.stringify(next) === JSON.stringify(picks))
            return;
        picks = next;
        picksFile.setText(JSON.stringify(next));
    }
    // `key`: ScreenPrefs.keyFor() of the screen; "" is the general wallpaper.
    function shownOn(key: string): string {
        return showPreview ? previewPath : ownLists[key] !== undefined && picks[key]?.list === ownLists[key] ? picks[key].path : actualCurrent;
    }
    // The image of a screen did not load. True when it was its own: another
    // takes its place.
    function reject(key: string, path: string): bool {
        if (showPreview || path === actualCurrent || picks[key]?.path !== path || broken.includes(path))
            return false;
        broken = broken.concat([path]);
        turnScreens(false);
        return picks[key]?.path !== path;
    }
    function storeLists(next: var): void {
        if (!listsWritable)
            return;
        lists = next;
        listsFile.setText(JSON.stringify(next));
    }
    function labelsOf(path: string): var { return Lists.labelsOf(lists, canonical(path)); }
    function setLabels(path: string, names: var): void { storeLists(Lists.withLabels(lists, canonical(path), names)); }
    function isExcluded(path: string): bool { return lists.excluded.includes(canonical(path)); }
    function setExcluded(path: string, on: bool): void { storeLists(Lists.withExcluded(lists, canonical(path), on)); }

    property string waitingPath: ""
    onApplyingChanged: if (!applying && waitingPath) Qt.callLater(applyWaiting)
    function applyWaiting(): void {
        const path = waitingPath;
        if (applying || !path)
            return;
        waitingPath = "";
        apply(path);
    }

    function apply(path: string, by = "person", sky = ""): bool {
        const target = String(path ?? "").trim();
        // A person does not wait for the rotation or the weather: theirs goes
        // next, over what those were putting.
        if (target && applying && by === "person" && (pendingChoice ?? choice).by !== "person") {
            waitingPath = target;
            return true;
        }
        if (!target || applying || canonical(target) === canonical(actualCurrent))
            return false;
        stopPreview();
        pendingChoice = { by, sky };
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
        pendingChoice = { by: "person", sky: "" };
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
        if (!applying) {
            // By another way: a person's, from now. One of ours that came after
            // its time was up is still of who asked for it.
            if (choiceLoaded && choice.path && canonical(next) !== canonical(choice.path)) {
                const ours = pendingChoice && canonical(next) === canonical(lastApplyPath) ? pendingChoice : { by: "person", sky: "" };
                pendingChoice = null;
                setChoice({ path: next, by: ours.by, sky: ours.sky || choice.sky, at: Math.floor(Date.now() / 1000) });
            }
            return;
        }
        const confirmed = randomApply ? canonical(next) !== canonical(pendingApplyPath) : canonical(next) === canonical(pendingApplyPath);
        if (!confirmed)
            return;
        const generation = applyGeneration;
        lastApplyPath = next;
        // A person's choice keeps the sky it was made under; "" is none seen.
        if (pendingChoice)
            setChoice({ path: next, by: pendingChoice.by, sky: pendingChoice.sky || choice.sky, at: Math.floor(Date.now() / 1000) });
        pendingChoice = null;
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
        lists: root.lists
        list: root.listsState === "ok" ? CortetsuConfig.wallpaperList || "" : ""
        applier: root
        statePath: root.rotationStatePath
        onTurned: root.turnScreens(true)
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

    FileView {
        id: choiceFile
        path: `${root.stateRoot}/cortetsu/wallpaper/choice.json`
        atomicWrites: true
        printErrors: false
        onLoaded: { root.choice = Lists.parseChoice(text()); root.choiceLoaded = true; }
        onLoadFailed: root.choiceLoaded = true
    }

    FileView {
        id: picksFile
        path: `${root.stateRoot}/cortetsu/wallpaper/screens.json`
        atomicWrites: true
        printErrors: false
        onLoaded: { root.picks = Lists.parsePicks(text()); root.picksLoaded = true; }
        onLoadFailed: root.picksLoaded = true
    }

    FileView {
        id: listsFile
        path: `${root.stateRoot}/cortetsu/wallpaper/lists.json`
        atomicWrites: true
        printErrors: false
        onLoaded: { const read = Lists.parse(text()); root.lists = read.lists; root.listsState = read.state; }
        onLoadFailed: error => root.listsState = error === FileViewError.FileNotFound ? "ok" : "broken"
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
            onStreamFinished: if (!root.scanAgain) root.acceptScan(text)
        }
        // Later: `running` follows once this handler returns.
        onExited: if (root.scanAgain) Qt.callLater(root.reload) // qmllint disable signal-handler-parameters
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
