#!/usr/bin/env python3
"""One table for the two libraries that save a draft (7.2 F05, A72-11).

Rules and scenes are written by the same GuardedFile and keep their own draft.
The same steps go over both: draft, saved, refused, tried again, dropped,
changed from outside and read again. And what each one does on its own: a rule
turned off stops at once, saved or not; a scene waits.
"""
import os
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
AS_OWNER = ["setpriv", "--bounding-set=-dac_override,-dac_read_search"] if os.geteuid() == 0 else []
SHELL = r'''import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "services"

ShellRoot {
    id: root
    readonly property bool rules: Quickshell.env("DRAFT_OF") === "rules"
    readonly property var owner: rules ? CortetsuRules : DesktopScenes
    readonly property string path: `${Quickshell.env("XDG_CONFIG_HOME")}/cortetsu/${rules ? "rules" : "scenes"}.json`
    property int step: 0
    property int checks: 0
    function verify(value, reason) { if (!value) console.log("DRAFT_FAIL", step, reason, owner.state, owner.error); else checks++; }
    function add(name: string): string { return rules ? owner.add(name) : owner.save(name); }
    function names(): string { return (rules ? owner.rules.map(rule => rule.name) : owner.scenes.map(scene => scene.label)).join(); }
    function saved(): string { return (rules ? owner.confirmed.map(rule => rule.name) : owner.confirmed.scenes.map(scene => scene.label)).join(); }
    function disk(): string { look.reload(); const said = JSON.parse(look.text() || "{}"); return (rules ? said.rules ?? [] : said.scenes ?? []).map(item => item.name ?? item.label).join(); }
    FileView { id: look; path: root.path; preload: false; blockAllReads: true; printErrors: false }
    function sh(command: string): void { outside.command = ["sh", "-c", command, "sh", path]; outside.running = true; }
    Process { id: outside }
    property string one: ""

    // state, draft, confirmed, on disk, pending
    function at(state: string, draft: string, confirmed: string, file: string, pending: bool): void {
        const now = [owner.state, names(), saved(), disk(), owner.pending].join("|"), want = [state, draft, confirmed, file, pending].join("|");
        verify(now === want, `${now} and not ${want}`);
    }
    readonly property var steps: [
        () => CortetsuConfig.loaded && owner.state === "ok",
        () => { at("ok", "", "", "", false); one = add("uno"); at("ok", "uno", "", "", true); return true; },
        () => !owner.pending,
        () => { at("ok", "uno", "uno", "uno", false); if (rules) owner.change(one, { trigger: "power-connected", enabled: true, actions: [{ kind: "notice", value: "aviso" }] }); return true; },
        () => !owner.pending,
        // Refused: the draft is there, the file is as it was.
        () => { sh('chmod 500 "$(dirname "$1")"'); return true; },
        () => !outside.running,
        () => { add("dos"); return true; },
        () => owner.state === "failed",
        () => { at("failed", "uno,dos", "uno", "uno", true); owner.retry(); return true; },
        () => owner.state === "failed",
        // Only a rule: off holds from now, whatever the disk says.
        () => { at("failed", "uno,dos", "uno", "uno", true); if (rules) { verify(owner.active.length === 1, "on"); owner.change(one, { enabled: false }); verify(owner.active.length === 0, "off at once"); } return true; },
        () => owner.state === "failed",
        () => { owner.discard(); at("ok", "uno", "uno", "uno", false); add("tres"); return true; },
        () => owner.state === "failed",
        () => { sh('chmod 700 "$(dirname "$1")"'); return true; },
        () => !outside.running,
        () => { owner.retry(); return true; },
        () => !owner.pending,
        () => { at("ok", "uno,tres", "uno,tres", "uno,tres", false); owner.retry(); at("ok", "uno,tres", "uno,tres", "uno,tres", false); return true; },
        // Somebody else writes it: neither is lost, and nothing goes over it.
        () => { sh('sed -i s/tres/ajena/ "$1"'); return true; },
        () => !outside.running,
        () => { add("cuatro"); return true; },
        () => owner.state === "conflict",
        () => { at("conflict", "uno,tres,cuatro", "uno,tres", "uno,ajena", true); owner.retry(); verify(!add("cinco") && disk() === "uno,ajena", "written over"); return true; },
        () => owner.state === "conflict",
        () => { owner.reread(); return true; },
        () => owner.state === "ok",
        () => { at("ok", "uno,ajena", "uno,ajena", "uno,ajena", false); console.log("DRAFT_PASS", checks); Qt.quit(); return true; }
    ]
    Timer {
        interval: 40; repeat: true; running: true
        onTriggered: {
            try { if (root.step < root.steps.length && root.steps[root.step]()) root.step++; }
            catch (error) { console.log("DRAFT_FAIL", root.step, error); Qt.quit(); }
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.log("DRAFT_FAIL timeout at", root.step, root.owner.state, Quickshell.env("DRAFT_OF"), root.owner.note, root.disk(), JSON.stringify(root.rules ? root.owner.rules : root.owner.scenes)); Qt.quit(); } }
}
'''

with tempfile.TemporaryDirectory(prefix="ct-drafts-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)

    def run(owner: str) -> None:
        home = folder / owner
        (home / ".config/cortetsu").mkdir(parents=True)
        (home / "run").mkdir(mode=0o700)
        (home / ".config/cortetsu/preferences.json").write_text('{"schema": 1}')
        env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
               "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(home / "run"), "DRAFT_OF": owner, "QS_DISABLE_CRASH_HANDLER": "1",
               "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent", "PIPEWIRE_REMOTE": "none"}
        for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
            env.pop(key, None)
        done = subprocess.run([*AS_OWNER, "quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, capture_output=True, text=True, timeout=30)
        (home / ".config/cortetsu").chmod(0o700)
        output = done.stdout + done.stderr
        assert "DRAFT_PASS" in output and "DRAFT_FAIL" not in output, (owner, output[-2500:])

    with ThreadPoolExecutor(2) as pool:
        list(pool.map(run, ("rules", "scenes")))

print("PASS: rules and scenes draft, save, refuse, try again, drop and tell a change from outside by the same table")
