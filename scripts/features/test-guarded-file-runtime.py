#!/usr/bin/env python3
"""GuardedFile and what the two libraries do with it, in Quickshell (offscreen).

GuardedFile: a file that is not there is not an empty one; a write is told as
saved once it reads back; several in a row end in the last one; a file changed
by somebody else, or a folder that takes no writes, is left byte by byte and
the same text can be sent again; what is saved beside it is private and new.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
# CI runs as root, which no permission stops: without these two it is an owner like any other.
AS_OWNER = ["setpriv", "--bounding-set=-dac_override,-dac_read_search"] if os.geteuid() == 0 else []

SHELL = r"""import QtQuick
import Quickshell
import Quickshell.Io
import "services"

ShellRoot {
    id: root
    readonly property string dir: Quickshell.env("GUARD_DIR")
    property var log: []
    property int step: 0
    property int checks: 0
    function verify(value, reason) { if (!value) console.log("GUARD_FAIL", step, reason, taken, JSON.stringify(log)); else checks++; }
    property string taken: ""
    function take(): string { taken = log.join(); log = []; return taken; }
    function sh(command: string): void { outside.command = ["sh", "-c", command, "sh", dir]; outside.running = true; }
    Process { id: outside }

    component Watched: GuardedFile {
        id: watched
        required property string name
        path: `${root.dir}/${name}`
        onOpened: reason => root.log = root.log.concat([`${name}:opened:${reason}:${missing}:${base.length}`])
        onSaved: text => root.log = root.log.concat([`${name}:saved:${text}`])
        onRefused: reason => root.log = root.log.concat([`${name}:refused:${reason}`])
        onAdopted: root.log = root.log.concat([`${name}:adopted`])
    }
    Watched { id: fresh; name: "fresh.json" }
    Loader { id: others; active: false; sourceComponent: QtObject {
        property Watched zero: Watched { name: "zero.json" }
        property Watched denied: Watched { name: "denied.json" }
        property Watched damaged: Watched { name: "damaged.json" }
    } }

    readonly property var steps: [
        () => log.length === 1,
        () => { verify(take() === "fresh.json:opened::true:0", "missing"); fresh.write("1"); verify(fresh.busy && log.length === 0, "told before it was written"); fresh.write("2"); fresh.write("3"); return true; },
        () => log.length === 2 && !fresh.busy,
        () => { verify(take() === "fresh.json:saved:1,fresh.json:saved:3", "the last of several"); fresh.write("3"); verify(take() === "fresh.json:saved:3", "the same text is already saved"); sh("printf ajeno > $1/fresh.json"); return true; },
        () => !outside.running,
        () => { fresh.write("4"); verify(take() === "fresh.json:refused:conflict", "changed outside"); verify(fresh.peek().text === "ajeno", "the other change is there"); fresh.reread(); return true; },
        () => log.length === 1,
        () => { verify(take() === "fresh.json:opened::false:5", "read again"); sh("chmod 500 $1"); return true; },
        () => !outside.running,
        () => { fresh.write("5"); return true; },
        () => log.length === 1,
        () => { verify(take() === "fresh.json:refused:failed" && fresh.base === "ajeno" && fresh.peek().text === "ajeno", "no room"); sh("chmod 700 $1"); return true; },
        () => !outside.running,
        () => { fresh.write("5"); return true; },
        () => log.length === 1,
        () => { verify(take() === "fresh.json:saved:5", "the same text, sent again"); others.active = true; return true; },
        () => log.length === 3,
        () => {
            const said = take();
            for (const line of ["zero.json:opened::false:0", "denied.json:opened:denied:false:0", "damaged.json:opened::false:"])
                verify(said.includes(line), `${line} in ${said}`);
            others.item.damaged.saveCopy("recuperado");
            return true;
        },
        () => others.item.damaged.copy !== "",
        () => { others.item.damaged.adopt("sano"); return true; },
        () => log.length === 2,
        () => { verify(take() === "damaged.json:adopted,damaged.json:saved:sano", "goes on with what was read"); console.log("GUARD_PASS", checks); Qt.quit(); return true; }
    ]
    Timer {
        interval: 30; repeat: true; running: true
        onTriggered: {
            try { if (root.steps[root.step]()) root.step++; }
            catch (error) { console.log("GUARD_FAIL", root.step, error); Qt.quit(); }
        }
    }
    Timer { interval: 8000; running: true; onTriggered: { console.log("GUARD_FAIL timeout at", root.step, JSON.stringify(root.log), fresh.busy, JSON.stringify(fresh.peek()), fresh.base); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-guard-") as temporary:
    folder = Path(temporary)
    (folder / "services").mkdir()
    for name in ("GuardedFile.qml", "StoredFile.js"):
        shutil.copy(ROOT / "services" / name, folder / "services" / name)
    (folder / "shell.qml").write_text(SHELL)
    files = folder / "files"
    files.mkdir(mode=0o700)
    (files / "zero.json").write_bytes(b"")
    (files / "denied.json").write_text("{}")
    (files / "denied.json").chmod(0)
    original = b'{"schema":1,\xff\xfe roto'
    (files / "damaged.json").write_bytes(original)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "GUARD_DIR": str(files), "HOME": str(folder)}
    env.pop("WAYLAND_DISPLAY", None)
    try:
        result = subprocess.run([*AS_OWNER, "quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, capture_output=True, text=True, timeout=20)
    finally:
        files.chmod(0o700)
    output = result.stdout + result.stderr
    assert "GUARD_PASS" in output and "GUARD_FAIL" not in output, output
    for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
        assert marker not in output, output
    beside = {path.name.split("-")[0]: path for path in files.glob("damaged.*-*.json")}
    assert beside["damaged.original"].read_bytes() == original
    assert beside["damaged.recuperada"].read_text() == "recuperado"
    assert all(path.stat().st_mode & 0o777 == 0o600 for path in beside.values())
    assert (files / "damaged.json").read_text() == "sano"

print("PASS: a guarded file is told as saved once it reads back, never written over a change of somebody else, and its original stays beside")
