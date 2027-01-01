#!/usr/bin/env python3
"""Going to this version, back to an older one and forward again, with one HOME.

    python3 scripts/verification/rehearse-rollback.py [BASE...]

BASE is a commit of this clone; by default 7.1 (711c16ef), 7.0 (13d75204) and
what 7.0 started from (23ee020d), at the same time. Each step is a new process
of that version's own code, offscreen, in a temporary home with no session bus
and no helpers. The switch of generations itself is rehearsed by
scripts/features/test-cortetsu-build.py and cortetsu/rescue/tests/verify.rs.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASES = ("711c16ef", "13d75204", "23ee020d")
# As root no permission stops anything: without these two it is an owner like any other.
AS_OWNER = ["setpriv", "--bounding-set=-dac_override,-dac_read_search"] if os.geteuid() == 0 else []
# Files other programs own. No generation of the shell may touch them.
OTHERS = {".config/cortetsu/keybinds.json": '{"schema":1,"binds":[{"id":"x","keys":"SUPER+F9"}]}', ".local/state/cortetsu/clipboard/expiry.json": '{"t:1":1893456000}',
          ".local/state/cortetsu/projects.json": '{"recent":["/p/uno"]}'}
SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"

ShellRoot {
    id: root
    property int waited: 0
    // The scenes and rules are only named by the version that has them.
    function done(what) { console.log("REHEARSAL " + JSON.stringify(what)); Qt.quit(); }
    function said() {
        return { theme: CortetsuConfig.themeId, favourites: Array.from(CortetsuConfig.favouriteApps), spacing: CortetsuConfig.bottomHub.spacing,
            hidden: CortetsuConfig.notificationPrivate, visualiser: CortetsuConfig.visualiserEnabled, save: CortetsuConfig.saveState,
            screens: CortetsuConfig.screens, all: JSON.parse(JSON.stringify(CortetsuConfig.snapshot())), active: CortetsuContexts.activeId, contexts: CortetsuContexts.contexts.filter(item => !item.builtin).map(item => item.name) };
    }
    Timer {
        interval: 200; running: true; repeat: true
        property int step: 0
        onTriggered: {
            if (++root.waited > 60) return root.done({ failed: "time" });
            if (!CortetsuConfig.loaded || !CortetsuContexts.loaded) return;
            step++;
            if (step === 1) (EXTRA);  // naming them starts them reading their files
            if (step === 6) { STEP }
            if (step === 16) root.done(Object.assign(root.said(), EXTRA));
        }
    }
}
"""


def tree(folder, commit):
    folder.mkdir()
    if commit:
        archive = subprocess.run(["git", "-C", str(ROOT), "archive", commit, "cortetsu"], check=True, capture_output=True).stdout
        subprocess.run(["tar", "-x", "-C", str(folder), "--strip-components=1"], input=archive, check=True)
    else:
        shutil.copytree(ROOT / "cortetsu", folder, dirs_exist_ok=True, ignore=shutil.ignore_patterns("target", "tests"))
    return folder


def main(base):
    with tempfile.TemporaryDirectory(prefix="ct-back-") as temp:
        temp = Path(temp)
        old, new = tree(temp / "old", base), tree(temp / "new", None)
        home, run_dir, tools = temp / "home", temp / "run", temp / "bin"
        config, state = home / ".config/cortetsu", home / ".local/state/cortetsu"
        for folder in (config, state, tools):
            folder.mkdir(parents=True)
        run_dir.mkdir(mode=0o700)
        for tool in ("mkdir", "chmod"):
            (tools / tool).symlink_to(f"/usr/bin/{tool}")
        for name, text in OTHERS.items():
            (home / name).parent.mkdir(parents=True, exist_ok=True)
            (home / name).write_text(text)
        env = {"HOME": str(home), "PATH": str(tools), "XDG_RUNTIME_DIR": str(run_dir), "LANG": "C.UTF-8", "QT_QPA_PLATFORM": "offscreen",
               "QT_QUICK_BACKEND": "software", "QS_DISABLE_CRASH_HANDLER": "1", "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent",
               "DBUS_SYSTEM_BUS_ADDRESS": "unix:path=/nonexistent", "PIPEWIRE_REMOTE": "none"}

        def start(where, step="", extra="{}"):
            (where / "shell.qml").write_text(SHELL.replace("STEP", step).replace("EXTRA", extra))
            run = subprocess.run([*AS_OWNER, shutil.which("quickshell"), "-p", str(where / "shell.qml")], env=env, text=True, capture_output=True, timeout=60)
            output = run.stdout + run.stderr
            for line in output.splitlines():
                if "REHEARSAL " in line:
                    said = json.loads(line.split("REHEARSAL ", 1)[1])
                    assert "failed" not in said, output[-3000:]
                    return said
            raise AssertionError(output[-4000:])

        # An older installation, with choices of its own.
        first = start(old, """CortetsuConfig.selectTheme("washi"); CortetsuConfig.favouriteApps = ["kitty", "steam"];
            CortetsuConfig.bottomHub.spacing = "airy"; CortetsuConfig.save(); CortetsuContexts.duplicate("development");""")
        assert (first["theme"], first["favourites"], first["spacing"], len(first["contexts"])) == ("washi", ["kitty", "steam"], "airy", 1), first
        before = (config / "preferences.json").read_text()

        # This version reads it, a scene is saved and changed, a rule and a list too.
        hub = {"bottomHub.order": "apps,core,system", "bottomHub.hidden": "tray"}
        extra = """{ scenes: DesktopScenes.scenes.map(scene => scene.name ?? scene.label), rules: CortetsuRules.rules.length, list: CortetsuConfig.wallpaperList,
            leftover: CortetsuContexts.leftover, own: CortetsuContexts.custom.map(item => [item.scene, item.output]), output: CortetsuContexts.record.output }"""
        said = start(new, """const id = DesktopScenes.save("Trabajo"); DesktopScenes.rename(id, "Trabajo de noche"); CortetsuRules.add("Al conectar");
            CortetsuContexts.update(CortetsuContexts.custom[0].id, { scene: "scene-aaaaaa", output: "salida-1" });
            CortetsuConfig.screens = { "serial:X": { label: "X", name: "DP-9", overrides: %s } };
            CortetsuConfig.wallpaperList = "folder:noche"; CortetsuConfig.save(); CortetsuContexts.activate("presentation");""" % json.dumps(hub), extra)
        assert (said["theme"], said["favourites"], said["spacing"], said["contexts"]) == ("washi", ["kitty", "steam"], "airy", first["contexts"]), said
        assert (said["scenes"], said["rules"], said["list"]) == (["Trabajo de noche"], 1, "folder:noche"), said
        assert said["screens"]["serial:X"]["overrides"] == hub and said["own"] == [["scene-aaaaaa", "salida-1"]], said
        assert said["hidden"] and said["active"] == "presentation"
        again = start(new, "", extra)
        assert {**again, "save": ""} == {**said, "save": ""}, (said, again)
        compat = state / "compat"
        assert (compat.stat().st_mode & 0o777, sorted(path.name for path in compat.iterdir())) == (0o700, ["contexts.json", "preferences.json"]), "a copy, for its owner only"

        # Every field, at each leg: the older one and this one, in turns. What a
        # version writes is what the next reads, key by key.
        def legs():
            edits = [(old, {"favouriteApps": ["foot"], "projectSpace": ["terminal", "browser"], "notificationPrivate": False}, 'CortetsuConfig.setVariant("hub", "island");'),
                     (new, {"privateApps": ["org.x.Y"], "wallpaperList": "folder:dia", "idleTimeouts": [{"enabled": True, "timeout": 60000, "idleAction": "lock"}]}, ""),
                     (old, {"motionScale": 0.5, "favouriteApps": [], "screens": {"serial:X": {"label": "X", "name": "DP-9", "overrides": {"bottomHub.spacing": "airy"}}}}, ""),
                     (new, {"privateApps": []}, "")]
            previous, rows = None, 0
            # One that drops the Hub's order of a screen: `whole` says what comes back.
            apart = {"screens"} if '"bottomHub.order"' not in (old / "modules/ScreenPrefs.js").read_text() else set()
            for where, edit, more in edits:
                sets = "".join(f"CortetsuConfig[{json.dumps(key)}] = {json.dumps(value)};" for key, value in edit.items())
                after = start(where, sets + more + "CortetsuConfig.save();")["all"]
                # Read again by the same one, and by the other.
                for reader in (where, old if where is new else new):
                    seen = start(reader)["all"]
                    for key in set(seen) & set(after) - apart:
                        assert seen[key] == after[key], (key, "read by", "this one" if reader is new else base, seen[key], after[key])
                        rows += 1
                for key in set(previous or {}) & set(after) - set(edit) - {"variants"} - apart:
                    assert previous[key] == after[key], (key, "changed by nobody", previous[key], after[key])
                previous = {**(previous or {}), **after}
            assert {name: (home / name).read_text() for name in OTHERS} == OTHERS, "what is not the shell's"
            return rows
        whole_home = shutil.copytree(home, temp / "legs")
        rows = legs()
        shutil.rmtree(home)
        shutil.copytree(whole_home, home)

        # Back: the older one starts, keeps what it knows and is used.
        kept = {name: (config / name).read_bytes() for name in ("scenes.json", "rules.json")}
        saved = shutil.copytree(home, temp / "handover")
        back = start(old, """CortetsuContexts.deactivate(); CortetsuConfig.favouriteApps = ["kitty"]; CortetsuConfig.save();""")
        assert (back["theme"], back["favourites"], back["spacing"], back["contexts"]) == ("washi", ["kitty"], "airy", first["contexts"]), back
        assert {name: (config / name).read_bytes() for name in kept} == kept, "it does not touch what it does not know"
        # What the older one loses by itself. It cannot be changed any more: this
        # documents it, and what follows is what this version answers for.
        lost = {"wallpaper list": "wallpaperList" not in json.loads((config / "preferences.json").read_text()), "private mode left on": back["hidden"]}

        # Forward again: its changes, and what it had dropped.
        def whole(last):
            assert (last["theme"], last["favourites"], last["contexts"], last["scenes"], last["rules"]) == (
                "washi", ["kitty"], first["contexts"], ["Trabajo de noche"], 1), last
            assert (last["list"], last["own"]) == ("folder:noche", [["scene-aaaaaa", "salida-1"]]), last
            assert last["screens"]["serial:X"]["overrides"] == hub, last
            assert last["active"] == "" and last["hidden"] == back["hidden"], "a private mode nobody can explain stays on"
            assert ("notificationPrivate" in last["leftover"]) == back["hidden"], last
        # With no room for writing it is all there too, and the copy is not lost.
        config.chmod(0o555)
        try:
            whole(start(new, "", extra))
        finally:
            config.chmod(0o755)
        whole(start(new, "", extra))
        assert json.loads((config / "preferences.json").read_text())["wallpaperList"] == "folder:noche", "and on disk"
        done = start(new, "CortetsuContexts.giveBackLeftover();", extra)
        assert not done["hidden"] and done["leftover"] == [], done
        last = start(new, 'CortetsuConfig.wallpaperList = ""; CortetsuConfig.save();', extra)
        assert last["list"] == "" and start(new, "", extra)["list"] == "", "taken away here, it does not come back"

        # The older one, not touching the context: it is told again all it had.
        shutil.rmtree(home)
        shutil.copytree(saved, home)
        start(old, """CortetsuConfig.favouriteApps = ["kitty"]; CortetsuConfig.save(); CortetsuContexts.duplicate("focus");""")
        still = start(new, "", extra)
        assert still["active"] == "presentation" and still["hidden"] and len(still["contexts"]) == 2 and still["leftover"] == [], still
        off = start(new, "CortetsuContexts.deactivate();", extra)
        assert not off["hidden"] and off["leftover"] == [], off

        # The copy is of no use, and keys are missing: it starts with what the
        # file says, writes, and never with what is of uncertain origin.
        good = json.loads((saved / ".local/state/cortetsu/compat/preferences.json").read_text())
        torn = {**good, "data": {**good["data"], "screens": {"serial:X": None}, "wallpaperList": 7}}
        for name, text in {"damaged": "{", "a null screen": json.dumps(torn), "somebody else's": json.dumps({**good, "profile": "other"}), "gone": None}.items():
            shutil.rmtree(home)
            shutil.copytree(saved, home)
            data = json.loads((config / "preferences.json").read_text())
            for key in ("wallpaperList", "wallpaperByScreen"):
                data.pop(key, None)
            data["screens"] = {}
            (config / "preferences.json").write_text(json.dumps(data))
            copy = state / "compat/preferences.json"
            copy.unlink() if text is None else copy.write_text(text)
            odd = start(new, "CortetsuConfig.save();", "{ list: CortetsuConfig.wallpaperList }")
            assert (odd["theme"], odd["favourites"], odd["list"], odd["screens"], odd["save"]) == ("washi", ["kitty", "steam"], "", {}, "saved"), (name, odd)
            assert json.loads(copy.read_text())["data"]["favouriteApps"] == ["kitty", "steam"], name
            assert any((state / "compat").glob("preferences.apartada-*.json")) == (name in ("damaged", "somebody else's")), name

        # It left another context on: what it had dropped is asked about later.
        shutil.rmtree(home)
        shutil.copytree(saved, home)
        other = start(old, """CortetsuContexts.deactivate(); CortetsuContexts.activate("development");""")
        assert other["active"] == "development", other
        assert start(new, "", extra)["leftover"] == [], "not while another one is on"
        off = start(new, "CortetsuContexts.deactivate();", extra)
        assert ("notificationPrivate" in off["leftover"]) == other["hidden"], off

        # Nothing can be written: it starts all the same, and says so.
        (config / "preferences.json").write_text(before)
        config.chmod(0o555)
        try:
            stuck = start(new, 'CortetsuConfig.favouriteApps = []; CortetsuConfig.save();')
            assert stuck["theme"] == "washi" and stuck["save"] == "failed", ("a write that had to fail did not", stuck)
            assert start(new)["favourites"] == ["kitty", "steam"], "and what was there is untouched"
        finally:
            config.chmod(0o755)
        print(f"rehearsal: PASS from {base} and back, {rows} values compared over four legs")
        print("  lost by the older one, and recovered:", ", ".join(name for name, was in lost.items() if was) or "nothing")


if __name__ == "__main__":
    if len(sys.argv) == 2:
        main(sys.argv[1])
    else:
        running = [subprocess.Popen([sys.executable, __file__, base]) for base in sys.argv[1:] or BASES]
        sys.exit(max([abs(process.wait()) for process in running]))
