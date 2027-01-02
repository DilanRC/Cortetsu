#!/usr/bin/env python3
"""Production notification QML and native owner on a private offscreen session.

No compositor or existing desktop is used. A test-only process barrier delays
one native save so dismissal/clear and a later arrival can be interleaved
without replacing the owner's merge implementation or its returned JSON.
"""
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]

SHELL_QML = r'''
import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "services"

ShellRoot {
    id: root
    readonly property bool initialized: Notifs.loaded && CortetsuNotifications.loaded
    property var held: null
    Item { id: holder }
    IpcHandler {
        target: "harness"
        function state(): string {
            return JSON.stringify({
                live: Notifs.notClosed().map(item => item.summary),
                popups: Notifs.popups().map(item => item.summary),
                fullscreenDone: Notifs.popups().filter(item => item.fullscreenDone).map(item => item.summary),
                facadeCount: CortetsuNotifications.count,
                facadeSummaries: CortetsuNotifications.history.map(entry => entry.summary),
                dnd: Notifs.dnd, dndReady: Notifs.dndStorageReady,
                facadeDnd: CortetsuNotifications.dnd, statusReady: CortetsuNotifications.statusReady,
                loaded: Notifs.loaded, historyReady: CortetsuNotifications.historyReady,
                writing: Notifs.snapshotInFlight, writeError: Notifs.lastWriteError,
                clearRevision: Notifs.clearState?.revision ?? -1,
                clearPending: Notifs.clearState?.pending ?? false,
                notifsParses: Notifs.historyParses, facadeParses: CortetsuNotifications.historyParses,
                checks: Notifs.historyChecks
            });
        }
        function reading(on: bool): void { CortetsuNotifications.readHistory(on); }
        function appLimit(value: int): void { CortetsuConfig.notificationHistoryAppLimit = value; }
        function toggleDnd(): void { CortetsuNotifications.toggleDnd(); }
        // Told before its own copy of the file is read again: the text it still has is the good one.
        function toldBroken(): bool { CortetsuNotifications.unreadable(); return CortetsuNotifications.historyReady; }
        function clear(): void { CortetsuNotifications.clear(); }
        function missClearEnd(): void { Notifs.clearState = {revision: Notifs.clearState.revision, pending: true}; }
        // The history was read, then a clear ran whole, then its marker is read.
        // Says what each reader holds: the old text must serve neither.
        function clearedInBetween(): string {
            const known = [CortetsuNotifications.clearState, Notifs.clearState];
            const next = {revision: known[0].revision + 1, pending: false};
            CortetsuNotifications.historyAwaitingClear = true;
            CortetsuNotifications.applyClearState(next);
            CortetsuNotifications.applyClearState(next); // a late notice of the same marker
            Notifs.historyAwaitingClear = true;
            Notifs.applyClearState(next);
            Notifs.applyClearState(next);
            const held = [CortetsuNotifications.history.length, Notifs.savedIds.size];
            CortetsuNotifications.clearState = known[0];
            Notifs.clearState = known[1];
            return JSON.stringify(held);
        }
        function close(summary: string): void { Notifs.notClosed().find(item => item.summary === summary).close(); }
        // What a popup does while it leaves the screen.
        function hold(summary: string): void { root.held = Notifs.notClosed().find(item => item.summary === summary); root.held.lock(holder); }
        function release(): void { root.held.unlock(holder); }
        function invoke(summary: string): void { Notifs.notClosed().find(item => item.summary === summary).actions[0].invoke(); }
    }
}
'''

STUBS = {
    "modules/CortetsuConfig.qml": "pragma Singleton\nimport Quickshell\nSingleton { function forScreen(screen, path) { return undefined } property int notificationFullscreenExpireTimeout: 1000; property bool suppressNotificationsInFullscreen: false; property int notificationDefaultExpireTimeout: 2500; property bool notificationExpire: true; property list<string> mutedNotificationApps: []; property int notificationHistoryLimit: 0; property int notificationHistoryAppLimit: 0; property bool toastDndChanged: false }\n",
    "modules/CortetsuHypr.qml": "pragma Singleton\nimport Quickshell\nSingleton { function fullscreenOn(screen): bool { return false } }\n",
    "modules/CortetsuShellState.qml": "pragma Singleton\nimport Quickshell\nSingleton { function anySidebarOpen(): bool { return false } }\n",
    # Global compositor shortcuts are unrelated to the private D-Bus server.
    "modules/CortetsuShortcut.qml": "import QtQuick\nQtObject { property string name; property string description; signal pressed() }\n",
}
COPIES = ("services/Notifs.qml", "services/NotifData.qml", "services/CortetsuProcessLauncher.qml", "modules/CortetsuNotifications.qml",
          "modules/CortetsuNotificationModel.js", "modules/CortetsuRetryTimer.qml")

WRAPPER = r'''
import os, subprocess, sys, time
from pathlib import Path
native = os.environ['NOTIFICATION_NATIVE']
args = sys.argv[1:]
if args != ['patch']:
    os.execv(native, [native, *args])
payload = sys.stdin.buffer.read(1024 * 1024 + 1)
base = Path(os.environ['NOTIFICATION_FIXTURE'])
failing = base / 'fail-next-save'
if failing.exists():
    failing.unlink()
    sys.exit(75)
if (base / 'refuse-saves').exists():
    with (base / 'refused').open('a') as refused:
        refused.write('.')
    sys.exit(75)
gate = base / 'hold-next-merge'
if gate.exists():
    gate.unlink()
    (base / 'merge-entered').write_bytes(payload)
    deadline = time.monotonic() + 6
    while not (base / 'release-merge').exists():
        if time.monotonic() >= deadline:
            print('fixture merge barrier timed out', file=sys.stderr)
            sys.exit(2)
        time.sleep(.02)
    (base / 'release-merge').unlink()
result = subprocess.run([native, *args], input=payload, capture_output=True, timeout=6)
sys.stdout.buffer.write(result.stdout)
sys.stderr.buffer.write(result.stderr)
sys.exit(result.returncode)
'''


def wait_for(predicate, what: str, timeout: float = 12.0):
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        try:
            last = predicate()
            if last:
                return last
        except (AssertionError, ValueError, FileNotFoundError, subprocess.SubprocessError):
            pass
        time.sleep(0.05)
    raise AssertionError(f"timeout esperando: {what} (último valor: {last!r})")


def native_binary() -> Path:
    requested = os.environ.get("CORTETSU_NOTIFICATIONS_BINARY")
    candidates = [Path(requested)] if requested else [
        ROOT / "dist/native/cortetsu-notifications-rs",
        ROOT / "cortetsu/notification-helper/target/release/cortetsu-notifications-rs",
        ROOT / "cortetsu/notification-helper/target/debug/cortetsu-notifications-rs",
    ]
    for path in candidates:
        if path.is_file() and os.access(path, os.X_OK):
            return path.resolve()
    raise RuntimeError("Build the native notification owner before running this QML gate")


def stop(process):
    if process is None:
        return
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=4)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        process.wait(timeout=4)


def main() -> int:
    quickshell = shutil.which("quickshell") or shutil.which("qs")
    if not quickshell or any(not shutil.which(tool) for tool in ("dbus-daemon", "notify-send")):
        raise RuntimeError("This runtime gate requires Quickshell, dbus-daemon and notify-send")
    native = native_binary()
    with tempfile.TemporaryDirectory(prefix="czn", dir="/tmp") as temporary:
        base = Path(temporary)
        runtime = base / "r"
        runtime.mkdir(mode=0o700)
        shell = base / "shell"
        for folder in ("modules", "services"):
            (shell / folder).mkdir(parents=True)
        (shell / "shell.qml").write_text(SHELL_QML)
        for relative in COPIES:
            shutil.copyfile(ROOT / "cortetsu" / relative, shell / relative)
        for relative, text in STUBS.items():
            (shell / relative).write_text(text)
        binaries = base / "bin"
        binaries.mkdir()
        wrapper = binaries / "cortetsu-notifications"
        wrapper.write_text(f"#!{sys.executable}\n" + WRAPPER)
        wrapper.chmod(0o700)
        history = base / "state/cortetsu/notifs.json"
        status = base / "state/cortetsu/notification-status.json"
        env = {**os.environ, "HOME": str(base), "PATH": f"{binaries}:{os.environ['PATH']}", "LANG": "C.UTF-8",
            "XDG_RUNTIME_DIR": str(runtime), "XDG_CONFIG_HOME": str(base / "cfg"),
            "XDG_STATE_HOME": str(base / "state"), "XDG_CACHE_HOME": str(base / "cache"),
            "QT_QPA_PLATFORM": "offscreen", "NOTIFICATION_NATIVE": str(native), "NOTIFICATION_FIXTURE": str(base),
            "CORTETSU_NOTIFICATION_HISTORY_LIMIT": "12"}
        env.pop("WAYLAND_DISPLAY", None)
        env.pop("DISPLAY", None)
        env.pop("DBUS_SESSION_BUS_ADDRESS", None)
        bus = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address=1"], env=env,
            stdout=subprocess.PIPE, text=True, start_new_session=True)
        env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
        assert env["DBUS_SESSION_BUS_ADDRESS"].startswith("unix:"), "private D-Bus did not start"
        proc = None
        with (base / "qs.log").open("w") as log:
            try:
                def ipc(method="state", *args):
                    assert proc is not None and proc.poll() is None, "notification fixture exited"
                    result = subprocess.run([quickshell, "ipc", "--pid", str(proc.pid), "call", "harness", method, *args],
                        capture_output=True, text=True, timeout=4, env=env)
                    if result.returncode != 0:
                        return None
                    return json.loads(result.stdout) if method in ("state", "toldBroken", "clearedInBetween") else True

                def start():
                    nonlocal proc
                    proc = subprocess.Popen([quickshell, "-p", str(shell / "shell.qml"), "--no-color"], env=env,
                        stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
                    wait_for(lambda: (s := ipc()) and s["loaded"] and s["historyReady"]
                             and s["dndReady"] and s["statusReady"] and not s["writing"], "QML history and DND ready")
                    assert ipc("reading", "true") is True

                def snapshot():
                    return json.loads(history.read_text()) if history.exists() else []

                def notify(summary, timeout="0", replaces=None):
                    # timeout=None sends the client default, expire_timeout -1.
                    flags = [] if timeout is None else ["-t", timeout]
                    if replaces is not None:
                        flags += ["--replace-id", str(replaces)]
                    result = subprocess.run(["notify-send", "--print-id", "-a", "Prueba", *flags, summary, "cuerpo"],
                        env=env, check=True, timeout=4, capture_output=True, text=True)
                    return int(result.stdout)

                def cli(*args):
                    return subprocess.run([str(native), *args], env=env, check=True, timeout=4,
                        capture_output=True, text=True).stdout

                def expect_live(expected):
                    expected = sorted(expected)
                    wait_for(lambda: (s := ipc()) and sorted(s["live"]) == expected, f"live == {expected}")
                    wait_for(lambda: (s := ipc()) and sorted(s["facadeSummaries"]) == expected
                        and s["facadeCount"] == len(expected) and s["historyReady"] and not s["writing"]
                        and not s["clearPending"] and sorted(entry["summary"] for entry in snapshot()) == expected,
                        f"facade == {expected}")
                    assert sorted(entry["summary"] for entry in snapshot()) == expected
                    assert ipc()["writeError"] == "", ipc()

                def hold_next_merge():
                    wait_for(lambda: (s := ipc()) and not s["writing"], "idle writer")
                    (base / "merge-entered").unlink(missing_ok=True)
                    (base / "hold-next-merge").touch()

                def held_request():
                    return wait_for(lambda: json.loads((base / "merge-entered").read_text()), "merge at native barrier")

                start()
                assert json.loads(status.read_text())["dnd"] is False
                live_id = notify("Uno provisional")
                notify("Dos")
                expect_live(["Uno provisional", "Dos"])
                old = next(entry for entry in snapshot() if entry["summary"] == "Uno provisional")
                assert notify("Uno", replaces=live_id) == live_id
                expect_live(["Uno", "Dos"])
                assert next(entry for entry in snapshot() if entry["summary"] == "Uno")["id"] == old["id"]
                first = next(entry for entry in snapshot() if entry["summary"] == "Uno")
                assert {"id", "summary", "body", "appName", "time"} <= first.keys()

                # One arrival parses the history in neither reader, whatever its
                # length: the owner answers with the digest of what it wrote. The
                # request names the new entry alone.
                assert ipc("reading", "false") is True
                wait_for(lambda: (s := ipc()) and not s["writing"], "idle before counting parses")
                time.sleep(0.8)
                before = ipc()
                hold_next_merge()
                notify("Contada")
                request = held_request()
                assert [e["summary"] for e in request["added"]] == ["Contada"] and not request["changed"], request
                (base / "release-merge").touch()
                wait_for(lambda: ipc()["facadeCount"] == 3 and len(snapshot()) == 3 and not ipc()["writing"], "arrival saved")
                time.sleep(0.8)
                after = ipc()
                notifs_parses = after["notifsParses"] - before["notifsParses"]
                facade_parses = after["facadeParses"] - before["facadeParses"]
                assert notifs_parses == 0, notifs_parses
                assert facade_parses == 0, facade_parses
                # Nor is the whole file read twice to see that it is ours.
                assert after["checks"] - before["checks"] == 1, (before, after)
                assert "md5" not in (ROOT / "cortetsu/modules/CortetsuNotifications.qml").read_text()
                # An edit by another writer reaches the count with nobody reading.
                cli("dismiss", next(entry for entry in snapshot() if entry["summary"] == "Contada")["id"])
                wait_for(lambda: (s := ipc()) and s["facadeCount"] == 2 and "Contada" not in s["live"], "edit counted unread")
                # A file nobody can read is not counted as the last good one.
                whole = history.read_text()
                assert ipc("toldBroken") is False, "what is still in memory is not the file"
                wait_for(lambda: (s := ipc()) and s["historyReady"] and s["facadeCount"] == 2, "and it is asked again")
                history.write_text("{")
                wait_for(lambda: (s := ipc()) and not s["historyReady"], "a broken file is said")
                history.write_text(whole)
                wait_for(lambda: (s := ipc()) and s["historyReady"] and s["facadeCount"] == 2, "and it is back")
                notify("Contada")
                wait_for(lambda: ipc()["facadeCount"] == 3 and len(snapshot()) == 3 and not ipc()["writing"], "arrival saved again")
                assert ipc("reading", "true") is True
                expect_live(["Uno", "Dos", "Contada"])
                cli("dismiss", next(entry for entry in snapshot() if entry["summary"] == "Contada")["id"])
                expect_live(["Uno", "Dos"])

                # Delay a real merge while CLI dismisses a saved item and a new
                # notification arrives after the frozen request was sent.
                hold_next_merge()
                notify("Tres")
                request = held_request()
                assert [entry["summary"] for entry in request["added"]] == ["Tres"]
                assert request["clear_revision"] == 0
                cli("dismiss", first["id"])
                notify("Cuatro")
                (base / "release-merge").touch()
                expect_live(["Dos", "Tres", "Cuatro"])

                stop(proc)
                start()
                expect_live(["Dos", "Tres", "Cuatro"])

                # A save the owner did not take is sent again on its own, with
                # nothing else arriving: an arrival and a dismissal alike.
                (base / "fail-next-save").touch()
                notify("Reintentada")
                wait_for(lambda: (s := ipc()) and s["writeError"] == "OWNER_UNAVAILABLE", "the save failed")
                expect_live(["Dos", "Tres", "Cuatro", "Reintentada"])
                (base / "fail-next-save").touch()
                assert ipc("close", "Reintentada") is True
                wait_for(lambda: (s := ipc()) and s["writeError"] == "OWNER_UNAVAILABLE", "the removal failed")
                expect_live(["Dos", "Tres", "Cuatro"])

                # A previously completed clear is not replayed when the new
                # notification's merge reads back the old empty array.
                held = ipc("clearedInBetween")
                assert held == [0, 0], f"the text read before the clear came back: {held}"
                assert ipc("clear") is True
                expect_live([])
                # The end of a clear can go by unseen: two writes in a row, one
                # notice of change. It is read again without anything else arriving.
                assert ipc("missClearEnd") is True
                wait_for(lambda: (s := ipc()) and not s["clearPending"], "the end of the clear, read again", timeout=5)
                notify("Despues")
                expect_live(["Despues"])
                hold_next_merge()
                notify("Pendiente")
                request = held_request()
                assert any(entry["summary"] == "Pendiente" for entry in request["added"])
                cli("clear")
                wait_for(lambda: (s := ipc()) and s["live"] == []
                    and s["clearRevision"] > request["clear_revision"], "explicit clear revision reached QML")
                # This arrives after clear was observed, but before the old
                # request returns. Its ID cannot be dismissed by that reply.
                notify("Nueva")
                (base / "release-merge").touch()
                expect_live(["Nueva"])

                # Missing DND storage cannot turn a confirmed enabled value
                # into false, and no popup appears while status is unavailable.
                cli("dnd", "on")
                wait_for(lambda: (s := ipc()) and s["dnd"] and s["facadeDnd"], "DND enabled readback")
                held_status = status.with_suffix(".held")
                status.rename(held_status)
                wait_for(lambda: (s := ipc()) and not s["dndReady"] and not s["statusReady"], "missing DND detected")
                assert ipc()["dnd"] is True and ipc()["facadeDnd"] is True
                notify("Silencio")
                wait_for(lambda: (s := ipc()) and "Silencio" in s["live"], "notification accepted while DND missing")
                assert "Silencio" not in ipc()["popups"]
                held_status.rename(status)
                wait_for(lambda: (s := ipc()) and s["dndReady"] and s["statusReady"], "DND storage recovered")
                assert ipc("toggleDnd") is True
                wait_for(lambda: (s := ipc()) and not s["dnd"] and not s["facadeDnd"], "facade DND toggle confirmed")
                expect_live(["Nueva", "Silencio"])

                # expire_timeout -1 (notify-send without -t) uses the configured
                # default; 0 stays until dismissed. Before the fix, -1 never expired.
                notify("Fija")
                notify("Breve", None)
                wait_for(lambda: (s := ipc()) and {"Fija", "Breve"} <= set(s["popups"]), "both popups shown")
                wait_for(lambda: (s := ipc()) and "Breve" in s["fullscreenDone"],
                    "the fullscreen deadline of a default-timeout popup comes first")
                assert "Fija" not in ipc()["fullscreenDone"], ipc()
                wait_for(lambda: (s := ipc()) and "Breve" not in s["popups"], "default-timeout popup expired")
                assert "Fija" in ipc()["popups"], ipc()
                assert "Breve" in ipc()["live"], "an expired popup stays in the history"
                wait_for(lambda: (s := ipc()) and "Breve" in s["facadeSummaries"] and not s["writing"]
                    and "Breve" in [entry["summary"] for entry in snapshot()], "expired popup persisted in history")
                timed = notify("Temporizada", "2200")
                wait_for(lambda: (s := ipc()) and "Temporizada" in s["popups"], "timed popup shown")
                time.sleep(1.15)
                assert notify("Renovada", "2200", timed) == timed
                wait_for(lambda: (s := ipc()) and "Renovada" in s["popups"], "replacement remains a popup")
                time.sleep(1.2)
                assert "Renovada" in ipc()["popups"], "equal-timeout replacement must outlive the old deadline"
                wait_for(lambda: (s := ipc()) and "Renovada" not in s["popups"], "replacement eventually expires")

                # The sender closes its notification: an invoked action that
                # is not resident, or CloseNotification. The popup and the
                # live entry go with it instead of lingering on screen.
                answer = subprocess.Popen(["notify-send", "-t", "0", "-a", "Prueba", "-A", "ok=Aceptar",
                    "Accion", "cuerpo"], env=env, stdout=subprocess.PIPE, text=True)
                wait_for(lambda: (s := ipc()) and "Accion" in s["popups"], "action popup shown")
                assert ipc("invoke", "Accion") is True
                assert answer.communicate(timeout=4)[0].strip() == "ok"
                wait_for(lambda: (s := ipc()) and "Accion" not in s["popups"] and "Accion" not in s["live"],
                    "invoked notification leaves the screen")
                closing = notify("Retirada")
                wait_for(lambda: (s := ipc()) and "Retirada" in s["popups"], "popup to be withdrawn shown")
                assert ipc("hold", "Retirada") is True
                subprocess.run(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                    "--object-path", "/org/freedesktop/Notifications",
                    "--method", "org.freedesktop.Notifications.CloseNotification", str(closing)],
                    env=env, check=True, timeout=4, capture_output=True)
                wait_for(lambda: (s := ipc()) and "Retirada" not in s["popups"] and "Retirada" not in s["live"],
                    "notification withdrawn by its sender leaves the screen")
                time.sleep(0.4)
                assert ipc("release") is True
                # The history is capped: past the limit the oldest are closed,
                # the file still saves and the newest stay.
                for number in range(1, 16):
                    notify(f"Tope {number}", "2000")
                limit = 12
                newest = [f"Tope {number}" for number in range(4, 16)]
                wait_for(lambda: (s := ipc()) and sorted(s["live"]) == sorted(newest) and not s["writing"]
                    and s["writeError"] == "" and sorted(e["summary"] for e in snapshot()) == sorted(newest),
                    "history capped to the newest entries and still saved")
                assert len(snapshot()) == limit
                # A limit by app applies as soon as it changes.
                assert ipc("appLimit", "3") is True
                expect_live(["Tope 13", "Tope 14", "Tope 15"])
                # An owner that keeps failing is asked less and less often,
                # also while the queue is longer than one request.
                stop(proc)
                model = shell / "modules/CortetsuNotificationModel.js"
                text = model.read_text()
                assert text.count("patchLimit = 512 * 1024") == 1
                model.write_text(text.replace("patchLimit = 512 * 1024", "patchLimit = 300"))
                start()
                cli("clear")
                expect_live([])
                (base / "refuse-saves").touch()
                for name in ("Cola 1", "Cola 2", "Cola 3"):
                    notify(name)
                time.sleep(4)
                tries = len((base / "refused").read_text())
                assert 2 <= tries <= 6, f"{tries} saves in 4 s against an owner that refuses them"
                (base / "refuse-saves").unlink()
                expect_live(["Cola 1", "Cola 2", "Cola 3"])
                log.flush()
                output = (base / "qs.log").read_text()
                assert "ReferenceError" not in output and "TypeError" not in output, output
                # What its sender closed is not closed again.
                assert "destroyed notification" not in output, output
            except Exception:
                log.flush()
                print((base / "qs.log").read_text()[-6000:])
                raise
            finally:
                stop(proc)
                stop(bus)
    print("PASS: native notification QML readback, concurrent dismissal/clear, later arrivals, restart and DND recovery")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
