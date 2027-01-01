pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../.."
import "../../../services"
import "ProjectRecents.js" as Recents

// Recent projects of the launcher (">proy texto"): the folders and workspaces
// VS Code and its variants and the JetBrains IDEs remember, read from their
// own files and shown with the editor that opens them. The files are read
// once when the mode is entered (and again only if the last read is older
// than `cacheMs`); typing filters the cached list. Nothing is read while the
// mode is off. Only editors with an executable on PATH are listed, and only
// paths that still exist. With Ajustes › Lanzador › «Al abrir un proyecto»
// the editor opens with its terminal or its page in a workspace of their own
// (`cortetsu-project`), and a second time goes back to them.
QtObject {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    // XDG_CONFIG_HOME when it is an absolute path, else ~/.config.
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || "").startsWith("/")
        ? Quickshell.env("XDG_CONFIG_HOME") : `${home}/.config`
    // Why the list may be incomplete, shown when it is empty.
    property string note: ""
    readonly property int maxResults: 30
    readonly property int cacheMs: 30000
    // idle | loading | ready
    property string status: "idle"
    property string query: ""
    property var results: []
    property bool active: false

    property var all: []
    property double loadedAt: 0

    function prefixFor(): string {
        return `${CortetsuConfig.actionPrefix}proy `;
    }

    // Called by the launcher on every edit of the search text.
    function update(text: string): void {
        const on = text.startsWith(prefixFor());
        root.query = on ? text.slice(prefixFor().length).trim() : "";
        if (!on) {
            root.active = false;
            root.consider("");
            root.plan = null;
            root.sent = "";
            return;
        }
        if (!root.active) {
            root.active = true;
            if (Date.now() - root.loadedAt > root.cacheMs && !job.running)
                root.load();
        }
        root.shape();
    }

    function shorten(path: string): string {
        return root.home && path.startsWith(`${root.home}/`) ? `~${path.slice(root.home.length)}` : path;
    }

    function shape(): void {
        if (root.status === "loading" && root.all.length === 0) {
            root.results = [];
            return;
        }
        root.results = Recents.filter(root.all, root.query, root.maxResults).map(item => {
            const name = Recents.nameAmong(item.path, root.all.map(other => other.path));
            const folder = item.path.endsWith(".code-workspace") ? Recents.parentOf(item.path) : item.path;
            return {
                id: `${item.ide}:${item.path}`,
                name,
                desc: root.describe(item),
                icon: "code",
                dangerous: false,
                secondary: { label: qsTr("Abrir la carpeta"), run: list => {
                    list.screenState.launcher = false;
                    CortetsuProcessLauncher.openUri(folder);
                } },
                onClicked: list => root.choose(item, () => list.screenState.launcher = false)
            };
        });
    }

    function open(item: var, accepted = []): void {
        const scene = DesktopScenes.forProject(item.path);
        if (scene)
            DesktopScenes.suggest(scene.id);
        if (CortetsuConfig.projectSpace.length === 0) {
            CortetsuProcessLauncher.launchPersistent([item.exe, item.path], "", item.ide);
            return;
        }
        Quickshell.execDetached(["cortetsu-project", "open", root.request(item, accepted)]);
    }
    function request(item: var, accepted: var): string {
        const extra = CortetsuConfig.projectSpace;
        return JSON.stringify({
            path: item.path,
            editor: item.exe,
            terminal: extra.includes("terminal") ? [...CortetsuConfig.terminalCommand] : [],
            browser: extra.includes("browser"),
            namesake: root.hasNamesake(item),
            accepted
        });
    }

    // Another project of the list with the same name in another folder: a
    // window's title does not say which of the two it has.
    function hasNamesake(item: var): bool {
        const name = Recents.baseName(item.path);
        return root.all.some(other => other.path !== item.path && Recents.baseName(other.path) === name);
    }

    // What opening the selected project would do: `cortetsu-project plan` reads
    // and starts nothing. { id, failed, parts, workspace }; only with more than
    // the editor to open. `failed` is why there is no answer: that is not the
    // same as an answer with nothing missing, and it opens nothing.
    property var plan: null
    property string considered: ""
    // The project whose missing programs were said and is waiting for the yes,
    // and which ones those were.
    property string asked: ""
    property var told: []
    property bool changed: false
    // Enter was pressed on it: { id, item, close }, until its plan is read again.
    property var chosen: null
    // Already on its way: another Enter while the launcher closes is not another order.
    property string sent: ""
    function idOf(item: var): string { return `${item.ide}:${item.path}`; }
    function consider(id: string): void {
        if (id === considered)
            return;
        considered = id;
        asked = "";
        changed = false;
        chosen = null;
        if (id && CortetsuConfig.projectSpace.length > 0)
            settle.restart();
        else
            settle.stop();
    }
    property Timer settle: Timer {
        interval: 180
        onTriggered: root.look()
    }
    function look(): void {
        const item = root.chosen?.item ?? root.all.find(entry => root.idOf(entry) === root.considered);
        if (!item || planner.running || !planner.answered)
            return;
        planner.item = item;
        planner.command = ["cortetsu-project", "plan", root.request(item, [])];
        planner.answered = false;
        planner.running = true;
        deadline.restart();
    }
    // Enter: what is missing is read again and only then it opens. With
    // something missing that was not said yet, the row says it and another
    // Enter opens the rest.
    function choose(item: var, close: var): void {
        const id = root.idOf(item);
        if (root.sent === id || root.chosen?.id === id)
            return;
        if (CortetsuConfig.projectSpace.length === 0) {
            root.sent = id;
            close();
            root.open(item);
            return;
        }
        root.settle.stop();
        root.considered = id;
        root.chosen = { id, item, close };
        root.shape();
        root.look();
    }
    function settled(item: var): void {
        const { id, close } = root.chosen;
        root.chosen = null;
        const missing = root.plan.parts.filter(part => part.state === "missing").map(part => part.id);
        const same = root.asked === id && missing.every(part => root.told.includes(part));
        if (root.plan.failed || root.plan.parts.length === 0 || missing.length > 0 && !same) {
            root.changed = !root.plan.failed && root.asked === id;
            root.asked = root.plan.failed ? "" : id;
            root.told = missing;
            root.shape();
            return;
        }
        root.asked = "";
        root.sent = id;
        close();
        root.open(item, missing);
    }
    function partLabel(id: string): string {
        return ({ editor: qsTr("el editor"), terminal: qsTr("la terminal"), browser: qsTr("el navegador") })[id] ?? id;
    }
    function describe(item: var): string {
        const place = `${root.shorten(item.path)} · ${item.ide}`;
        const scene = DesktopScenes.forProject(item.path);
        const more = scene ? qsTr(" · propone la escena «%1»").arg(scene.label) : "";
        if (root.chosen?.id === root.idOf(item))
            return qsTr("Comprobando qué abre… · %1").arg(place);
        if (root.plan?.id !== root.idOf(item))
            return place + more;
        if (root.plan.failed)
            return qsTr("No se pudo comprobar qué abre: %1. Intro lo reintenta").arg(root.plan.failed);
        if (root.plan.parts.length === 0)
            return qsTr("No hay nada que abrir · %1").arg(place);
        const named = state => root.plan.parts.filter(part => part.state === state).map(part => root.partLabel(part.id)).join(", ");
        const missing = named("missing"), launch = named("launch"), open = named("open");
        if (missing)
            return root.asked === root.idOf(item) ? (root.changed ? qsTr("Ha cambiado: ahora falta %1. Intro otra vez abre lo demás") : qsTr("Falta %1. Intro otra vez abre lo demás")).arg(missing) : qsTr("Falta %1 · %2").arg(missing).arg(place);
        return (launch ? open ? qsTr("Vuelve a %1 y abre %2").arg(open).arg(launch) : qsTr("Abre %1").arg(launch) : qsTr("Vuelve a %1").arg(open))
            + (launch.includes(root.partLabel("editor")) && root.hasNamesake(item) ? qsTr(" por su ruta, que hay otro con ese nombre") : "")
            + (root.plan.workspace > 0 ? qsTr(" en el escritorio %1").arg(root.plan.workspace) : "") + more;
    }
    // startup inventory: cortetsu:launcher-project-plan (on a selected project only)
    property Process planner: Process {
        property var item: null
        property bool answered: true
        stdout: StdioCollector { id: planned }
        stderr: StdioCollector { id: complaint }
        onExited: code => root.answer(code === 0 ? Recents.parsePlan(planned.text) ?? { failed: qsTr("respuesta no válida"), parts: [], workspace: 0 }
            : { failed: complaint.text.trim().split("\n").pop().replace(/^cortetsu-project: /, "") || qsTr("el programa falló"), parts: [], workspace: 0 })
        // One that could not even start says nothing else.
        onRunningChanged: {
            if (running)
                return;
            if (!answered)
                root.answer({ failed: qsTr("no se pudo iniciar cortetsu-project"), parts: [], workspace: 0 });
            else if (root.chosen)
                Qt.callLater(root.look);
        }
    }
    property Timer deadline: Timer {
        interval: 5000
        onTriggered: {
            root.answer({ failed: qsTr("no respondió"), parts: [], workspace: 0 });
            planner.running = false;
        }
    }
    function answer(read: var): void {
        if (planner.answered)
            return;
        planner.answered = true;
        deadline.stop();
        const id = root.idOf(planner.item);
        root.plan = Object.assign({ id }, read);
        if (root.considered !== id)
            Qt.callLater(root.look);
        else if (root.chosen?.id === id)
            root.settled(planner.item);
        else
            root.shape();
    }

    // The reading is a short chain of argv commands, one at a time:
    // which → find → sqlite3 per state.vscdb → tail → find (existence).
    property var jobs: []
    property string stage: ""
    property var installed: ({})
    property var found: []
    property var wanted: []
    property var gathered: []

    function load(): void {
        root.status = "loading";
        root.installed = {};
        root.found = [];
        root.gathered = [];
        root.note = "";
        root.jobs = [{ stage: "which", command: ["which", ...Recents.candidateNames()] }];
        root.advance();
    }

    function advance(): void {
        if (root.jobs.length === 0) {
            root.finish();
            return;
        }
        const next = root.jobs[0];
        root.jobs = root.jobs.slice(1);
        root.stage = next.stage;
        root.wanted = next.wanted ?? [];
        job.command = next.command;
        job.running = true;
    }

    function finish(): void {
        root.all = root.gathered;
        root.loadedAt = Date.now();
        root.status = "ready";
        root.shape();
    }

    function collect(source: var, paths: var): void {
        root.gathered = root.gathered.concat(Recents.candidates(source, paths, root.installed));
    }

    function received(code: int, text: string): void {
        if (root.stage === "which") {
            root.installed = Recents.executables(text);
            const roots = [`${root.configDir}/JetBrains`];
            for (const name in Recents.vscode) {
                roots.push(`${root.configDir}/${name}/User/globalStorage`);
                if (Recents.vscode[name].shared)
                    roots.push(Recents.sharedHistory(root.home, Recents.vscode[name].shared));
            }
            root.jobs = [{ stage: "find", command: ["find", "-L", ...roots, "-maxdepth", "3", "-type", "f",
                "(", "-name", "recentProjects.xml", "-o", "-name", "storage.json", "-o", "-name", "state.vscdb", ")"] }];
        } else if (root.stage === "find") {
            root.found = Recents.sources(text, root.configDir, root.home);
            const readable = root.found.filter(s => s.kind !== "vscode-db");
            // The editors' own history first, so the list keeps source order.
            const queue = [];
            const databases = root.found.filter(s => s.kind === "vscode-db");
            if (databases.length > 0 && !root.installed.sqlite3)
                root.note = qsTr("Falta sqlite3: no se puede leer el historial de VS Code");
            if (root.installed.sqlite3)
                for (const source of root.found.filter(s => s.kind === "vscode-db"))
                    queue.push({ stage: `db:${source.file}`,
                                 command: [root.installed.sqlite3, "-cmd", ".timeout 500", "-readonly", source.file, Recents.DB_QUERY] });
            if (readable.length > 0)
                queue.push({ stage: "tail", wanted: readable.map(s => s.file),
                             command: ["tail", "-v", "-n", "+1", "--", ...readable.map(s => s.file)] });
            root.jobs = queue;
        } else if (root.stage === "tail") {
            const files = Recents.splitTail(text, root.wanted);
            for (const source of root.found.filter(s => s.kind !== "vscode-db" && files.hasOwnProperty(s.file)))
                root.collect(source, source.kind === "jetbrains" ? Recents.parseJetbrains(files[source.file], root.home)
                                                               : Recents.parseVscodeStorage(files[source.file]));
        } else if (root.stage.startsWith("db:")) {
            const file = root.stage.slice(3);
            const source = root.found.find(s => s.file === file);
            if (source && code === 0)
                root.collect(source, Recents.parseVscodeHistory(text));
            else if (source)
                root.note = qsTr("sqlite3 no pudo leer el historial de %1 (¿base bloqueada?)").arg(source.ide);
        } else if (root.stage === "exist") {
            root.gathered = Recents.existing(root.gathered, text);
        }
        if (root.jobs.length === 0 && root.stage !== "exist") {
            root.gathered = Recents.unique(root.gathered);
            if (root.gathered.length > 0)
                root.jobs = [{ stage: "exist", command: ["find", ...root.gathered.map(item => item.path), "-maxdepth", "0"] }];
        }
        root.advance();
    }

    // startup inventory: cortetsu:launcher-projects (on query only)
    // On demand only: the first read starts when ">proy " is typed, never
    // at startup, and the reads are one short argv command at a time.
    property Process job: Process {
        stdout: StdioCollector { id: output }
        // Failing commands are normal here (find on a missing root, find on
        // a vanished project): the answer is whatever they printed.
        onExited: code => root.received(code, output.text)
    }
}
