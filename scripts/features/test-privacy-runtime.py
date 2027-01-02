#!/usr/bin/env python3
"""Privacy, with the real helper, the real panel and the real page, offscreen.

    python3 scripts/features/test-privacy-runtime.py NATIVE_DIR

A temporary home and a private D-Bus: the clipboard, clipse and the permissions
of the session are never touched. Where xdg-permission-store is installed, a
permission is granted and taken back in it for real.
"""
import fcntl
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
STORE = Path("/usr/lib/xdg-permission-store")
SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "modules/clipboard"
import "modules/settings/sections"
import "services"

ShellRoot {
    id: shell
    function find(item, name) {
        if (item?.objectName === name) return item;
        for (const child of item?.children ?? []) {
            const hit = find(child, name);
            if (hit) return hit;
        }
        return null;
    }
    // Every text on screen and everything a screen reader is told.
    function words(item) {
        if (!item || !item.visible) return "";
        let all = [item.text, item.Accessible?.name, item.Accessible?.description].filter(part => typeof part === "string").join("\\n");
        for (const child of item.children ?? []) all += "\\n" + words(child);
        return all;
    }
    Process { id: copier }
    IpcHandler {
        target: "privacy"
        function state(): string {
            return JSON.stringify({ busy: ClipboardGuard.busy, status: ClipboardGuard.status, failure: ClipboardGuard.failure, due: ClipboardGuard.due, stale: ClipboardGuard.stale, loss: ClipboardGuard.loss,
                entries: panel.item?.filteredEntries.map(entry => entry.item.recorded) });
        }
        function hide(on: bool): void { CortetsuConfig.notificationPrivate = on; }
        function reveal(): void { shell.find(panel.item, "clipboardReveal").clicked(); }
        function search(text: string): void { panel.item.query = text; }
        function panelWords(): string { return shell.words(panel.item); }
        function expire(recorded: string): void { panel.item.toggleExpiry(panel.item.filteredEntries.find(entry => entry.item.recorded === recorded)); }
        function remove(recorded: string): void { panel.item.deleteEntry(panel.item.filteredEntries.find(entry => entry.item.recorded === recorded)); }
        function pin(recorded: string): void { panel.item.togglePin(panel.item.filteredEntries.find(entry => entry.item.recorded === recorded)); }
        function clear(): void { panel.item.clearNonPinned(); }
        function exclude(id: string): void { ClipboardGuard.exclude(id, true); }
        function refresh(): void { ClipboardGuard.refresh(); }
        function row(name: string): string {
            const row = shell.find(page.item, name);
            return JSON.stringify(row && [row.title, row.detail, row.value ?? null, row.checked ?? null, row.disabled]);
        }
        function saved(total: int): void { CortetsuNotifications.adopt(total); }
        function toggle(name: string, on: bool): void { shell.find(page.item, name).toggled(on); }
        function reread(): void { shell.find(page.item, "permissionsRead").activated(); }
        function permission(): string { return shell.find(page.item, "permission")?.value ?? ""; }
    }
    FloatingWindow {
        visible: true
        implicitWidth: 1000
        implicitHeight: 800
        Loader {
            id: panel
            anchors.fill: parent
            sourceComponent: Content {
                screen: null
                clipboardVisible: true
                imageCopy: copier
                screenState: QtObject { property var cortetsuState: QtObject { function setRetained(name, value) {} } }
            }
        }
        Loader {
            id: page
            width: 900
            sourceComponent: PrivacySection { context: null }
        }
    }
}
"""


def main(native):
    base = Path(tempfile.mkdtemp(prefix="ct-priv-"))
    home, tree = base / "home", base / "tree"
    tools, run_dir, clipse = base / "tools", base / "run", home / ".config/clipse"
    for folder in (tools, clipse / "tmp_files", tree):
        folder.mkdir(parents=True)
    run_dir.mkdir(mode=0o700)

    def script(name, body):
        (tools / name).write_text(f"#!/bin/sh\n{body}\n")
        (tools / name).chmod(0o755)

    helper = f'exec "{native}/cortetsu-desktop-runtime" cortetsu-privacy "$@"'
    script("cortetsu-privacy", helper)
    script("clipse", f'cat >> "{base}/stored"')
    # Stays as the real one does, and says how it was called.
    script("wl-paste", f'echo "$@" >> "{base}/watched"\nwhile :; do sleep 0.2; done')
    (clipse / "config.json").write_text(json.dumps({"maxHistory": 100, "deleteAfter": 0, "excludedApps": ["KeePassXC"]}))
    picture = clipse / "tmp_files/a.png"
    picture.write_bytes(b"\x89PNG")
    history = clipse / "clipboard_history.json"
    history.write_text(json.dumps({"clipboardHistory": [
        {"value": "clave-secreta", "recorded": "2026-12-31 03:00:01", "pinned": False, "filePath": "null"},
        {"value": "", "recorded": "2026-12-31 03:00:02", "pinned": False, "filePath": str(picture)},
        {"value": "https://ejemplo.test/ficha", "recorded": "2026-12-31 03:00:03", "pinned": True, "filePath": "null"}]}))
    for name in ("modules", "components", "services", "theme", "assets", "utils", "data"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, tree / name)
    content = tree / "modules/clipboard/Content.qml"
    content.write_text(content.read_text().replace("required property ShellScreen screen", "required property var screen"))
    (tree / "shell.qml").write_text(SHELL)

    env = {"HOME": str(home), "PATH": f"{tools}:/usr/bin", "XDG_RUNTIME_DIR": str(run_dir), "LANG": "es_CR.UTF-8",
           "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "QS_DISABLE_CRASH_HANDLER": "1"}
    bus = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address=1"], env=env, stdout=subprocess.PIPE, text=True)
    env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
    log = (base / "qs.log").open("w")
    running = [bus]

    def ipc(*args):
        run = subprocess.run(["quickshell", "ipc", "-p", str(tree / "shell.qml"), "call", "--", "privacy", *args],
                             env=env, text=True, capture_output=True, timeout=20)
        return run.stdout.strip()

    def until(check, what):
        for _ in range(100):
            try:
                if check():
                    return
            except (json.JSONDecodeError, TypeError, KeyError):
                pass
            time.sleep(0.15)
        raise AssertionError(f"{what}\n{ipc('state')}\n{(base / 'qs.log').read_text()[-3000:]}")

    def state():
        return json.loads(ipc("state"))

    def row(name):
        return json.loads(ipc("row", name))

    def privacy(*args, copied=None):
        return subprocess.run(["cortetsu-privacy", *args], env=env, input=copied, text=True, capture_output=True, timeout=20)

    try:
        # The two that listen, each with this helper in between.
        for kind in ("text", "image/png"):
            running.append(subprocess.Popen([str(tools / "wl-paste"), "--type", kind, "--watch", "cortetsu-privacy", "store"], env=env))
        time.sleep(0.3)
        running.append(subprocess.Popen(["quickshell", "-p", str(tree / "shell.qml")], env=env, stdout=log, stderr=log))
        until(lambda: state()["status"]["watcher"] == "cortetsu" and len(state()["entries"]) == 3, "the panel and the helper answer")
        assert privacy("watch").returncode == 0 and len((base / "watched").read_text().splitlines()) == 2, "a second one is not started"

        # «Modo privado»: neither the text, nor its address, nor the image, nor a search that tells.
        assert "clave-secreta" in ipc("panelWords")
        ipc("hide", "true")
        until(lambda: "Texto oculto" in ipc("panelWords"), "the panel hides")
        said = ipc("panelWords")
        assert "Imagen oculta" in said and not any(secret in said for secret in ("clave-secreta", "ejemplo.test", "a.png")), said
        ipc("search", "clave")
        assert state()["entries"] == []
        ipc("search", "")
        ipc("reveal")
        until(lambda: "clave-secreta" in ipc("panelWords"), "«Mostrar» shows it")
        ipc("hide", "false")

        # What expires goes by itself, with its file, and the panel follows.
        ipc("expire", "2026-12-31 03:00:01")
        ipc("expire", "2026-12-31 03:00:02")
        until(lambda: len(state()["status"]["expiring"]) == 2 and state()["due"] > time.time() * 1000 + 500_000, "two expire in ten minutes")
        assert "se borra a las" in ipc("panelWords")
        deadlines = home / ".local/state/cortetsu/clipboard/expiry.json"
        assert "clave" not in deadlines.read_text()
        deadlines.write_text(json.dumps({key: time.time() + 1 for key in json.loads(deadlines.read_text())}))
        ipc("refresh")
        until(lambda: state()["entries"] == ["2026-12-31 03:00:03"], "they left by themselves")
        assert not picture.exists() and not deadlines.exists()
        until(lambda: state()["due"] == 0, "and nothing is awaited")

        # A history that cannot be read: it fails once and is not asked again at once.
        good = history.read_text()
        ipc("expire", "2026-12-31 03:00:03")
        until(lambda: len(state()["status"]["expiring"]) == 1, "one more expires")
        history.write_text("{")
        deadlines.write_text(json.dumps({key: time.time() - 1 for key in json.loads(deadlines.read_text())}))
        script("cortetsu-privacy", f'echo "$1" >> "{base}/asked"\n{helper}')
        ipc("refresh")
        until(lambda: "sweep" in (base / "asked").read_text(), "it tries")
        time.sleep(2)
        assert (base / "asked").read_text().count("sweep") == 1, "a sweep that fails is repeated without end"
        history.write_text(good)
        privacy("expire", "2026-12-31 03:00:03", "off")
        ipc("refresh")
        until(lambda: state()["due"] == 0 and state()["failure"] == "", "and it recovers")

        # An answer cut short: the last one stays, marked old, and the queue goes on.
        script("cortetsu-privacy", f'if [ "$1" = exclude ]; then printf "{{"; exit 0; fi\n{helper}')
        ipc("exclude", "org.ejemplo.Uno")
        ipc("expire", "2026-12-31 03:00:03")
        until(lambda: len(state()["status"]["expiring"]) == 1 and state()["failure"] == "" and not state()["stale"], "the order after a broken answer")
        ipc("exclude", "org.ejemplo.Uno")
        until(lambda: state()["stale"] and state()["failure"] and state()["status"]["count"] == 1, "the last answer stays, marked")
        script("cortetsu-privacy", helper)
        privacy("expire", "2026-12-31 03:00:03", "off")
        ipc("refresh")
        until(lambda: state()["due"] == 0 and not state()["stale"], "and it recovers again")

        # Valid JSON that is not an answer: each is refused, and the next order goes.
        good_answer = json.loads(privacy("status").stdout)
        for wrong in ({"expiring": []}, {"expiring": {"1": "mañana"}}, {"expiring": {"1": None}}, {"watcher": "otro"}, {"watcher": ["cortetsu"]},
                      {"count": -1}, {"count": "3"}, {"paused": "no"}, {"waiting": None}, {"excluded": {}}, {"excluded": [1]}):
            (base / "wrong.json").write_text(json.dumps({**good_answer, "count": 77, **wrong}))
            script("cortetsu-privacy", f'if [ "$1" = exclude ]; then cat "{base}/wrong.json"; exit 0; fi\n{helper}')
            ipc("exclude", "org.ejemplo.Uno")
            until(lambda: state()["stale"] and state()["failure"] and not state()["busy"], f"{wrong} is refused")
            assert state()["status"]["count"] == 1, wrong
            ipc("refresh")
            until(lambda: not state()["stale"] and state()["status"]["count"] == 1, f"the next one goes after {wrong}")
        script("cortetsu-privacy", helper)

        # A copy that got no turn: it is said at once, by kind, and the next one of its kind takes it back.
        turn = (home / ".local/state/cortetsu/clipboard/history.lock").open("w")
        fcntl.flock(turn, fcntl.LOCK_EX)
        assert subprocess.run(["cortetsu-privacy", "store"], env={**env, "CORTETSU_CLIPBOARD_KIND": "text"}, input="SECRETO", text=True).returncode == 1
        until(lambda: state()["loss"] == "Historial ocupado: no se guardó el último texto copiado", "the loss is said")
        assert "Historial ocupado" in ipc("panelWords") and "SECRETO" not in ipc("panelWords") and row("clipboardLost")[0].startswith("Historial ocupado")
        turn.close()
        assert subprocess.run(["cortetsu-privacy", "store"], env={**env, "CORTETSU_CLIPBOARD_KIND": "text"}, input="", text=True).returncode == 0
        until(lambda: state()["loss"] == "" and "Historial ocupado" not in ipc("panelWords"), "and taken back")

        # From the panel, on what the file holds when it is asked.
        def entry(value, second):
            return {"value": value, "recorded": f"2026-12-31 03:00:{second}", "pinned": False, "filePath": "null", "suyo": 1}
        history.write_text(json.dumps({"clipboardHistory": [entry("uno", 20), entry("dos", 21), entry("tres", 22)]}))
        until(lambda: len(state()["entries"]) == 3, "the panel follows the file")
        ipc("remove", "2026-12-31 03:00:20")
        ipc("pin", "2026-12-31 03:00:21")
        until(lambda: [(e["value"], e["pinned"], e["suyo"]) for e in json.loads(history.read_text())["clipboardHistory"]] == [("dos", True, 1), ("tres", False, 1)], "one gone, one pinned")
        ipc("clear")
        until(lambda: [e["value"] for e in json.loads(history.read_text())["clipboardHistory"]] == ["dos"], "cleared but for the pinned one")
        history.write_text(good)
        until(lambda: len(state()["entries"]) == 1, "as it was")

        # What was saved with nobody reading the list still counts.
        ipc("saved", "7")
        until(lambda: row("privacyNotices")[2] == "7", "saved notices are counted")

        # Pausing from Settings: nothing new gets in until it is resumed.
        until(lambda: row("clipboardKeep")[3:] == [True, False], "it can be paused")
        privacy("store", copied="antes ")
        ipc("toggle", "clipboardKeep", "false")
        until(lambda: state()["status"]["paused"] and row("clipboardKeep")[3] is False, "paused")
        assert privacy("store", copied="SECRETO").returncode == 0
        assert "En pausa" in ipc("panelWords")
        ipc("toggle", "clipboardKeep", "true")
        until(lambda: not state()["status"]["paused"], "resumed")
        privacy("store", copied="después")
        assert (base / "stored").read_text() == "antes después"

        # Facts without a source are not a «no».
        for name in ("privacyCamera", "privacySharing"):
            assert row(name)[2] == "Sin información", row(name)
        assert row("clipboardExcluded")[2] == "1"

        if STORE.exists():
            call = ["busctl", f"--address={env['DBUS_SESSION_BUS_ADDRESS']}", "call", "org.freedesktop.impl.portal.PermissionStore",
                    "/org/freedesktop/impl/portal/PermissionStore", "org.freedesktop.impl.portal.PermissionStore"]
            running.append(subprocess.Popen([str(STORE)], env=env, stdout=log, stderr=log))
            time.sleep(0.5)
            ipc("reread")
            until(lambda: row("permissionsRead")[0] == "El portal no recuerda ninguno", "none yet")
            subprocess.run([*call, "Set", "sbsa{sas}v", "devices", "true", "camera", "1", "org.ejemplo.App", "1", "yes", "y", "0"], env=env, check=True)
            ipc("reread")
            until(lambda: row("permissionsRead")[0] == "1 permiso" and ipc("permission") == "Permitido", "one granted")
            subprocess.run([*call, "Delete", "ss", "devices", "camera"], env=env, check=True)
            ipc("reread")
            until(lambda: row("permissionsRead")[0] == "El portal no recuerda ninguno" and ipc("permission") == "", "taken back")
        else:
            print("privacy: SKIP the permission store, not installed")
        # Nobody answers: it is unknown, and it is not said that there are none.
        script("cortetsu-privacy", "exit 1")
        ipc("reread")
        until(lambda: row("permissionsRead")[0] == "Sin información", "unknown")
        text = (base / "qs.log").read_text()
        for complaint in ("ReferenceError", "TypeError", "Unable to assign", "is not a type", "Binding loop"):
            assert complaint not in text, text[-3000:]
        print("privacy: PASS")
    finally:
        for process in reversed(running):
            process.kill()
            process.wait()
        log.close()
        shutil.rmtree(base, ignore_errors=True)


if __name__ == "__main__":
    os.environ.pop("WAYLAND_DISPLAY", None)
    main(Path(sys.argv[1]).resolve())
