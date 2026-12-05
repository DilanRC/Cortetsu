#!/usr/bin/env python3
"""The portal file chooser end to end, on a private bus and an isolated shell.

The real cortetsu-file-chooser helper runs on a private session bus. The real
FileChooserHost runs in its own offscreen Quickshell instance (temporary HOME,
XDG_RUNTIME_DIR and copy of the tree), reached through the real `qs ipc call`
and the helper's private socket. A harness shell answers instead of the window
(`dialogEnabled: false`), and a Gio client plays xdg-desktop-portal by calling
org.freedesktop.impl.portal.FileChooser on the backend name. It checks:

  - an accepted OpenFile returns the file:// URI, the chosen filter and choice;
  - a cancelled dialog is response 1;
  - Request.Close reaches the shell (the request disappears) and the call ends
    with 2, and the next request still works;
  - two calls at once are shown one after the other.

Nothing touches the real session: a private dbus-daemon, no portal service of
the user and no real HOME. Skips (exit 0) without dbus-daemon, quickshell, PyGObject
or the built helper (CORTETSU_TEST_RUNTIME overrides its path).
"""
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"


def skip(why):
    print(f"SKIP: {why}")
    sys.exit(0)


try:
    import gi

    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
except (ImportError, ValueError):
    skip("PyGObject is not installed")

for tool in ("dbus-daemon", "quickshell", "qs"):
    if not shutil.which(tool):
        skip(f"{tool} is not installed")

candidates = [Path(p) for p in filter(None, [os.environ.get("CORTETSU_TEST_RUNTIME")])] + [
    ROOT / "desktop-runtime-rs/target/debug/cortetsu-desktop-runtime",
    ROOT / "desktop-runtime-rs/target/release/cortetsu-desktop-runtime",
]
BIN = next((p for p in candidates if p.is_file()), None)
if BIN is None:
    skip("cortetsu-desktop-runtime is not built")

SHELL = """import QtQuick
import Quickshell
import "modules"

ShellRoot {
    id: shell
    property string seen: ""

    FileChooserHost { id: host; dialogEnabled: false }

    // Answers like a user would: "hold" never answers, "cancel" cancels.
    Timer {
        interval: 40; repeat: true; running: true
        onTriggered: {
            const r = host.request;
            if (!r) {
                if (shell.seen !== "") { console.log("E2E_GONE " + shell.seen); shell.seen = ""; }
                return;
            }
            if (shell.seen === r.token) return;
            shell.seen = r.title;
            console.log("E2E_REQUEST " + r.method + " " + r.title);
            if (r.title === "hold") return;
            if (r.title === "cancel") { host.reply({ accept: false }); return; }
            host.reply({ accept: true, paths: [Quickshell.env("E2E_PICK")], filter: 0, choices: { enc: "l1" } });
        }
    }
}
"""

IFACE = "org.freedesktop.impl.portal.FileChooser"
NAME = "org.freedesktop.impl.portal.desktop.cortetsu"
OBJ = "/org/freedesktop/portal/desktop"


def wait_for(what, ready, seconds=40):
    end = time.time() + seconds
    while time.time() < end:
        if ready():
            return
        time.sleep(0.1)
    raise AssertionError(f"timeout waiting for {what}")


def call_open(bus, handle, title, out, key):
    options = {
        "filters": GLib.Variant("a(sa(us))", [("Texto", [(0, "*.txt")])]),
        "choices": GLib.Variant("a(ssa(ss)s)", [("enc", "Codificación", [("u8", "UTF-8"), ("l1", "Latin-1")], "u8")]),
    }
    body = GLib.Variant("(osssa{sv})", (handle, "org.example.App", "", title, options))
    try:
        out[key] = bus.call_sync(NAME, OBJ, IFACE, "OpenFile", body, None, Gio.DBusCallFlags.NONE, 30000).unpack()
    except GLib.Error as error:
        out[key] = error.message


with tempfile.TemporaryDirectory(prefix="cfc-", dir="/tmp") as temporary:
    base = Path(temporary)
    # A short runtime dir: the helper's socket path has a 108 byte limit.
    runtime = base / "r"
    home = base / "home"
    shell_dir = base / "s"
    for folder in (runtime, home / ".config", home / ".local/share", home / ".cache", home / ".local/state", shell_dir):
        folder.mkdir(parents=True, exist_ok=True)
    runtime.chmod(0o700)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, shell_dir / name)
    (shell_dir / "shell.qml").write_text(SHELL)
    # The offscreen platform has no layer shell, so StyledWindow cannot load: the
    # copy of the host drops its window block. The dialog itself is covered by
    # test-cortetsu-file-chooser-runtime.py; this test is the protocol.
    host_file = shell_dir / "modules/FileChooserHost.qml"
    text = host_file.read_text()
    start = text.index("    // The window exists only while")
    end = text.index("    IpcHandler {")
    host_file.write_text(text[:start] + text[end:])
    pick = home / "elegido.txt"
    pick.write_text("hola")

    bus_conf = base / "bus.conf"
    bus_conf.write_text(
        f'<busconfig><type>session</type><listen>unix:path={base}/bus</listen><auth>EXTERNAL</auth>'
        '<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow receive_sender="*"/>'
        '<allow own="*"/></policy></busconfig>')
    env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
    env.update({
        "HOME": str(home), "XDG_RUNTIME_DIR": str(runtime), "XDG_CONFIG_HOME": str(home / ".config"),
        "XDG_DATA_HOME": str(home / ".local/share"), "XDG_CACHE_HOME": str(home / ".cache"),
        "XDG_STATE_HOME": str(home / ".local/state"), "QT_QPA_PLATFORM": "offscreen",
        "DBUS_SESSION_BUS_ADDRESS": f"unix:path={base}/bus", "CORTETSU_SHELL_PATH": str(shell_dir),
        "CORTETSU_FILE_CHOOSER_IDLE_MS": "60000", "E2E_PICK": str(pick),
    })
    procs = []
    log = base / "qs.log"
    try:
        procs.append(subprocess.Popen(["dbus-daemon", f"--config-file={bus_conf}", "--nofork"], env=env))
        wait_for("the private bus", lambda: (base / "bus").exists())
        with log.open("w") as sink:
            qs = subprocess.Popen(["quickshell", "-p", str(shell_dir)], env=env, stdout=sink, stderr=subprocess.STDOUT)
        procs.append(qs)
        # The helper's ping decides readiness, exactly as in use.
        wait_for("the shell IPC", lambda: subprocess.run(
            ["qs", "-p", str(shell_dir), "ipc", "call", "filechooser", "ping"],
            env=env, capture_output=True, text=True).stdout.strip() == "ok")
        procs.append(subprocess.Popen([str(BIN), "cortetsu-file-chooser"], env=env,
                                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
        bus = Gio.DBusConnection.new_for_address_sync(
            env["DBUS_SESSION_BUS_ADDRESS"],
            Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)

        def lines():
            return [line for line in log.read_text().splitlines() if "E2E_" in line]

        def seen(text):
            return any(text in line for line in lines())

        def request(title, token):
            out = {}
            thread = threading.Thread(target=call_open, args=(bus, f"{OBJ}/request/t/{token}", title, out, "r"))
            thread.start()
            return thread, out

        # 1. Accepted: the URI, the filter and the choice come back.
        wait_for("the backend name", lambda: bus.call_sync(
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner",
            GLib.Variant("(s)", (NAME,)), None, Gio.DBusCallFlags.NONE, 2000).unpack()[0])
        thread, out = request("accept", "a1")
        thread.join(40)
        code, results = out["r"]
        assert code == 0, out
        assert results["uris"] == [pick.as_uri()], results
        assert results["current_filter"][0] == "Texto", results
        assert dict(results["choices"]) == {"enc": "l1"}, results

        # 2. Cancelled.
        thread, out = request("cancel", "c1")
        thread.join(40)
        assert out["r"][0] == 1, out

        # 3. Close reaches the shell, which drops the dialog; the call ends with 2.
        thread, out = request("hold", "h1")
        wait_for("the held request", lambda: seen("E2E_REQUEST open hold"))
        count = sum("E2E_GONE" in line for line in lines())
        bus.call_sync(NAME, f"{OBJ}/request/t/h1", "org.freedesktop.impl.portal.Request", "Close", None, None,
                      Gio.DBusCallFlags.NONE, 5000)
        thread.join(40)
        assert out["r"][0] == 2, out
        wait_for("the shell to drop the dialog", lambda: sum("E2E_GONE" in line for line in lines()) > count)

        # 4. Two at once: the second one is shown only after the first one ended.
        first, out_a = request("accept", "q1")
        second, out_b = request("cancel", "q2")
        first.join(40)
        second.join(40)
        assert {out_a["r"][0], out_b["r"][0]} == {0, 1}, (out_a, out_b)
        order = [line.split("E2E_REQUEST ", 1)[1] for line in lines() if "E2E_REQUEST" in line][-2:]
        assert sorted(order) == ["open accept", "open cancel"], order

        output = log.read_text()
        for marker in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
            assert marker not in output, output
        # The paths never reach the shell log: only the fixed E2E markers use titles.
        assert str(pick) not in output, "a path leaked to the shell log"
    finally:
        for proc in reversed(procs):
            proc.terminate()
        for proc in procs:
            try:
                proc.wait(10)
            except subprocess.TimeoutExpired:
                proc.kill()

print("PASS: the file chooser helper and the shell host answer each other end to end on a private bus")
