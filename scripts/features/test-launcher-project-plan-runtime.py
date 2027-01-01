#!/usr/bin/env python3
"""Enter on a recent project opens exactly what its row said (7.2 F09).

The real Projects service runs in Quickshell with a double of
`cortetsu-project` whose answers this test writes: broken output, an error, a
program that hangs or is not there, a program that leaves between two Enters.
What `open` receives is read from its own log: the path, and what was accepted
as missing. A reading that failed never opens anything.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = r"""
import QtQuick
import Quickshell
import Quickshell.Io
import "modules/launcher/services"
import "services"
import "modules"

ShellRoot {
    id: root
    property int at: 0
    property int closed: 0
    property int ticks: 0
    property string seen: ""
    readonly property string dir: Quickshell.env("PLAN_DIR")
    readonly property var list: ({ screenState: root.state })
    readonly property QtObject state: QtObject {
        property bool launcher: true
        onLauncherChanged: if (!launcher) { root.closed += 1; launcher = true; }
    }
    function row(name) { return Projects.results.find(item => item.name === name); }
    function ok(what, yes) { if (!yes) { console.error(`PLAN_FAIL ${root.at}: ${what} · ${JSON.stringify(Projects.results.map(r => [r.name, r.desc]))} · closed ${root.closed} · ${log.text()}`); Qt.quit(); } }
    function opened() { return log.text().split("\n").filter(Boolean).map(line => JSON.parse(line)); }
    // The double answers with what this file holds.
    function answers(text, mode = "") { answer.setText(text); answer.waitForJob(); how.setText(mode); how.waitForJob(); }
    function plan(terminal) { return JSON.stringify({ parts: [{ id: "editor", state: "launch" }, { id: "terminal", state: terminal }], workspace: 2 }); }
    FileView { id: answer; path: `${root.dir}/answer`; atomicWrites: true }
    FileView { id: how; path: `${root.dir}/mode`; atomicWrites: true; printErrors: false }
    FileView { id: log; path: `${root.dir}/opened`; watchChanges: true; onFileChanged: reload(); printErrors: false }

    readonly property var steps: [
        { do: () => { CortetsuConfig.projectSpace = ["terminal"]; Projects.update(Projects.prefixFor()); },
          until: () => Projects.status === "ready" },
        // Two with the same name say which is which, and the others nothing.
        { do: () => root.ok("names", JSON.stringify(Projects.results.map(r => r.name)) === JSON.stringify(["tienda (ana)", "tienda (luis)", "blog"])) },
        // A broken answer, then a program that fails: said, and nothing opens.
        { do: () => { root.answers("{ roto"); root.row("blog").onClicked(root.list); }, until: () => root.row("blog").desc.includes("No se pudo comprobar qué abre: respuesta no válida") },
        { do: () => root.ok("broken opens nothing", root.closed === 0 && root.opened().length === 0) },
        { do: () => { root.answers("", "fail"); root.row("blog").onClicked(root.list); }, until: () => root.row("blog").desc.includes("la carpeta ya no existe. Intro lo reintenta") },
        { do: () => root.ok("error opens nothing", root.closed === 0 && root.opened().length === 0) },
        // Retried with a good answer, three Enters in a row: once.
        { do: () => { root.answers(root.plan("launch")); for (let i = 0; i < 3; ++i) root.row("blog").onClicked(root.list); },
          until: () => root.opened().length === 1 },
        { do: () => root.row("blog").onClicked(root.list) },
        { wait: 6, do: () => root.ok("opened once", root.closed === 1 && root.opened().length === 1 && root.opened()[0].path.endsWith("/blog") && root.opened()[0].accepted.length === 0) },
        // Missing: said first. Between the two Enters another program leaves: said again.
        { do: () => { Projects.update("fuera"); Projects.update(Projects.prefixFor()); root.answers(root.plan("missing")); root.row("tienda (luis)").onClicked(root.list); },
          until: () => root.row("tienda (luis)").desc.startsWith("Falta la terminal. Intro otra vez") },
        { do: () => { root.answers(JSON.stringify({ parts: [{ id: "editor", state: "missing" }, { id: "terminal", state: "missing" }], workspace: 2 })); root.row("tienda (luis)").onClicked(root.list); },
          until: () => root.row("tienda (luis)").desc.startsWith("Ha cambiado: ahora falta el editor, la terminal") },
        { do: () => { root.ok("the change opens nothing", root.closed === 1 && root.opened().length === 1); root.answers(root.plan("missing")); root.row("tienda (luis)").onClicked(root.list); },
          until: () => root.opened().length === 2 },
        { do: () => root.ok("the one that was accepted", root.closed === 2 && root.opened()[1].path.endsWith("/luis/tienda") && JSON.stringify(root.opened()[1].accepted) === '["terminal"]') },
        // Another row, or the launcher closed, before the answer: nothing opens.
        { do: () => { Projects.update("fuera"); Projects.update(Projects.prefixFor()); root.answers(root.plan("launch"), "slow"); root.row("blog").onClicked(root.list); Projects.consider(root.row("tienda (ana)").id); } },
        { wait: 30, do: () => { root.ok("moved away", root.closed === 2 && root.opened().length === 2); root.row("tienda (ana)").onClicked(root.list); Projects.update(""); } },
        { wait: 30, do: () => { root.ok("closed before the answer", root.closed === 2 && root.opened().length === 2); Projects.update(Projects.prefixFor()); root.answers("", "hang"); root.row("blog").onClicked(root.list); },
          until: () => root.row("blog").desc.includes("no respondió") },
        // And after one that hung, the next Enter gets its answer.
        { do: () => { root.answers(root.plan("launch")); root.row("blog").onClicked(root.list); }, until: () => root.opened().length === 3 },
        // With nothing but the editor there is no plan to read.
        { do: () => { root.ok("after the hang", root.closed === 3); CortetsuConfig.projectSpace = []; Projects.update("fuera"); Projects.update(Projects.prefixFor()); root.answers("{ roto"); root.row("blog").onClicked(root.list); } },
        { do: () => root.ok("only the editor", root.closed === 4 && root.opened().length === 3) }
    ]
    Timer {
        interval: 40; repeat: true; running: true
        property bool started: false
        onTriggered: {
            if (!CortetsuConfig.loaded) return;
            const step = root.steps[root.at];
            if (!step) { stop(); console.log("PLAN_PASS"); Qt.quit(); return; }
            if (!started) {
                if (root.ticks++ < (step.wait ?? 0)) return;
                root.ticks = 0;
                started = true;
                step.do();
            }
            if (step.until && !step.until()) {
                if (++root.ticks > 200) { root.ok("timeout", false); stop(); }
                return;
            }
            root.ticks = 0;
            started = false;
            root.at += 1;
        }
    }
}
"""

DOUBLE = r"""#!/usr/bin/env python3
import json, os, sys, time
at = os.environ["PLAN_DIR"]
if sys.argv[1] == "open":
    with open(at + "/opened", "a") as log:
        log.write(json.dumps(json.loads(sys.argv[2])) + "\n")
    sys.exit()
mode = open(at + "/mode").read()
if mode == "fail":
    sys.exit("cortetsu-project: la carpeta ya no existe")
time.sleep({"slow": .6, "hang": 60}.get(mode, 0))
print(open(at + "/answer").read())
"""


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="cortetsu-plan-") as temporary:
        base = Path(temporary)
        tree, home, work, runtime, tools = (base / name for name in ("tree", "home", "plan", "run", "bin"))
        shutil.copytree(ROOT, tree, ignore=shutil.ignore_patterns("target", "node_modules", "tests"))
        for folder in (home, work, runtime, tools):
            folder.mkdir()
        runtime.chmod(0o700)
        entries = []
        for name in ("ana/tienda", "luis/tienda", "blog"):
            (home / "w" / name).mkdir(parents=True)
            entries.append({"folderUri": f"file://{home}/w/{name}"})
        store = home / ".config/Code/User/globalStorage"
        store.mkdir(parents=True)
        (store / "storage.json").write_text(json.dumps({"backupWorkspaces": {"workspaces": [], "folders": entries}}))
        for name, text in (("code", "#!/bin/sh\n"), ("cortetsu-project", DOUBLE)):
            (tools / name).write_text(text)
            (tools / name).chmod(0o755)
        for name in ("answer", "mode", "opened"):
            (work / name).write_text("")
        (tree / "PlanTest.qml").write_text(SHELL)
        environment = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DBUS_SESSION_BUS_ADDRESS")}
        environment |= {"HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / "state"), "XDG_CACHE_HOME": str(home / "cache"),
                        "XDG_DATA_HOME": str(home / "share"), "XDG_RUNTIME_DIR": str(runtime), "PLAN_DIR": str(work), "QT_QPA_PLATFORM": "offscreen",
                        "PATH": f"{tools}:{os.environ['PATH']}"}
        done = subprocess.run(["timeout", "40", "qs", "-p", str(tree / "PlanTest.qml"), "--no-color"], env=environment, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=45)
        output = done.stdout
        if "PLAN_PASS" not in output or "PLAN_FAIL" in output:
            print("\n".join(line for line in output.splitlines() if "WARN" in line or "ERROR" in line or "PLAN_" in line)[-2000:])
            return 1
    print("PASS: a project opens only what its row said, once, and never after a reading that failed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
