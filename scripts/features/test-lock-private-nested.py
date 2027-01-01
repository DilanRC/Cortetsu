#!/usr/bin/env python3
"""Nested Hyprland: with the session locked nothing private shows and nothing is asked of the network.

A player double of the private session bus changes song while it is locked, to
one whose title, cover and lyrics are marked. The lookup before the lock had
failed, so there was something to try again. The lock may name the song that
plays, unless its player is private; what a notification says and what was
copied never, and neither do the logs of the shell nor the diagnosis.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import http.server
import json
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PLAYER = '''
import sys, dbus, dbus.service, dbus.mainloop.glib
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
P, ROOT = "org.mpris.MediaPlayer2.Player", "org.mpris.MediaPlayer2"
def song(name, port):
    return dbus.Dictionary({"mpris:trackid": dbus.ObjectPath(f"/song/{name}"), "xesam:title": f"TITULO-{name}", "xesam:artist": dbus.Array([f"ARTISTA-{name}"], signature="s"),
        "mpris:artUrl": f"http://127.0.0.1:{port}/CARATULA-{name}.png", "mpris:length": dbus.Int64(200000000)}, signature="sv")
class Player(dbus.service.Object):
    def __init__(self, bus, port):
        self.port, self.meta = port, song("ANTES", port)
        super().__init__(bus, "/org/mpris/MediaPlayer2")
    def all(self, i):
        if i == ROOT: return dbus.Dictionary({"Identity": "Doble", "DesktopEntry": "doble", "CanQuit": False, "CanRaise": False, "HasTrackList": False, "SupportedUriSchemes": dbus.Array([], signature="s"), "SupportedMimeTypes": dbus.Array([], signature="s")}, signature="sv")
        return dbus.Dictionary({"PlaybackStatus": "Playing", "Metadata": self.meta, "Position": dbus.Int64(0), "Rate": 1.0, "MinimumRate": 1.0, "MaximumRate": 1.0, "Volume": 1.0,
            "CanGoNext": True, "CanGoPrevious": True, "CanPlay": True, "CanPause": True, "CanSeek": False, "CanControl": True}, signature="sv")
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="s", out_signature="a{sv}")
    def GetAll(self, i): return self.all(i)
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ss", out_signature="v")
    def Get(self, i, n): return self.all(i)[n]
    @dbus.service.signal("org.freedesktop.DBus.Properties", signature="sa{sv}as")
    def PropertiesChanged(self, i, c, n): pass
    @dbus.service.method("test.Player", in_signature="s")
    def Song(self, name):
        self.meta = song(name, self.port)
        self.PropertiesChanged(P, {"Metadata": self.meta}, [])
bus = dbus.SessionBus()
name = dbus.service.BusName("org.mpris.MediaPlayer2.doble", bus)
player = Player(bus, sys.argv[1])
print("ready", flush=True)
GLib.MainLoop().run()
'''
# In the lock surface itself: every text of it, and what a screen reader gets.
TEXTS = '''
    IpcHandler {
        target: "locktest"
        function hide(app: string): void { CortetsuConfig.privateApps = [app]; }
        function texts(): string {
            const out = [];
            const walk = item => {
                if (!item?.visible) return;
                for (const value of [item.text, item.Accessible?.name, item.Accessible?.description, item.source]) if (value) out.push(String(value));
                for (const child of item.children ?? []) walk(child);
            };
            walk(root.contentItem);
            return JSON.stringify(out);
        }
    }
'''


def main() -> int:
    asked: list[str] = []

    class Art(http.server.BaseHTTPRequestHandler):
        def do_GET(self):  # noqa: N802
            asked.append(self.path)
            self.send_error(503)

        def log_message(self, *_):
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Art)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    with tempfile.TemporaryDirectory(prefix="czl", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        surface = session.shell_dir.resolve() / "modules/lock/LockSurface.qml"
        text = surface.read_text()
        head = "    required property Pam pam\n"
        assert text.count(head) == 1
        surface.write_text(text.replace(head, head + TEXTS))
        lookups = session.base / "lookups.log"
        helper = session.home / ".local/bin/cortetsu-lyrics"
        helper.parent.mkdir(parents=True)
        # The remote is down: every lookup fails.
        helper.write_text(f'#!/bin/sh\n[ "$1" = serve ] && exec sleep 600\nprintf "%s\\n" "$*" >> "{lookups}"\n'
                          # One answers late, with the session locked by then.
                          'case "$*" in *TITULO-TARDE*) sleep 2; echo \'{"source":"lrclib","synced":false,"lines":[{"time":0,"text":"LETRA-PRIVADA"}]}\'; exit 0;; esac\nexit 1\n')
        helper.chmod(0o755)
        preferences = session.home / ".config/cortetsu/preferences.json"
        preferences.parent.mkdir(parents=True, exist_ok=True)
        preferences.write_text(json.dumps({"schema": 1, "toastNowPlaying": False}))
        player = None

        def seen() -> str:
            return session.ipc("locktest", "texts").stdout

        def looked() -> str:
            return lookups.read_text() if lookups.exists() else ""

        def song(name: str) -> None:
            subprocess.run(["busctl", f"--address={session.bus_address}", "call", "org.mpris.MediaPlayer2.doble", "/org/mpris/MediaPlayer2", "test.Player", "Song", "s", name], check=True, env=session.env(), stdout=subprocess.DEVNULL)

        try:
            session.start()
            player = subprocess.Popen([sys.executable, "-c", PLAYER, str(server.server_port)], env=session.env(), stdout=subprocess.PIPE, text=True)
            assert player.stdout.readline().strip() == "ready"
            H.wait_for(lambda: "TITULO-ANTES" in looked(), "la letra se busca con la sesión abierta")
            # A capture on screen, and another area being chosen.
            capture = session.base / "bin/cortetsu-area-capture"
            capture.write_text('#!/bin/sh\ncase "$1" in --*) exit 0;; esac\necho "$*" >> "%s/captures"\nmkdir -p "${2%%/*}"\nexec magick -size 120x120 xc:teal "$2"\n' % session.base)
            capture.chmod(0o755)
            captures = session.base / "captures"
            monitor = session.area(next(m for m in session.monitors() if m["focused"]))
            x, y = monitor["x"] + monitor["width"] // 2, monitor["y"] + monitor["height"] // 2

            def layers() -> set[str]:
                return {layer["namespace"] for output in session.hjson("layers").values() for level in output["levels"].values() for layer in level
                        if layer["namespace"] in ("cortetsu-area-picker", "cortetsu-screenshot-preview")}

            def choose(let_go: bool) -> None:
                session.ipc("picker", "open")
                H.wait_for(lambda: "cortetsu-area-picker" in layers(), "el selector de área")
                time.sleep(0.8)
                session.move(x, y)
                time.sleep(0.1)
                session.send(f"button {H.BTN_LEFT} 1")
                time.sleep(0.1)
                for step in (4, 60, 120):
                    session.move(x + step, y + step)
                    time.sleep(0.1)
                if let_go:
                    session.send(f"button {H.BTN_LEFT} 0")
            choose(True)
            H.wait_for(lambda: "cortetsu-screenshot-preview" in layers(), "la captura a la vista")
            song("TARDE")
            H.wait_for(lambda: "TITULO-TARDE" in looked(), "una letra pedida antes de bloquear")
            choose(False)
            song("ANTES")
            session.ipc("lock", "lock")
            H.wait_for(lambda: not layers(), "ni el recorte ni la captura siguen al bloquear")
            session.send(f"button {H.BTN_LEFT} 0")
            session.ipc("picker", "open")
            session.ipc("picker", "record")
            time.sleep(0.6)
            assert not layers() and captures.read_text().count("\n") == 1, (layers(), captures.read_text())
            H.wait_for(lambda: "TITULO-ANTES" in seen(), "el bloqueo dice qué suena")
            # The card of the lock shows the cover there already was.
            H.settled(lambda: len(asked), "la carátula de antes", quiet=1)
            before, count = len(asked), looked().count("\n")
            song("NUEVA")
            subprocess.run(["busctl", f"--address={session.bus_address}", "call", "org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify",
                            "susssasa{sv}i", "Mensajes", "0", "", "ASUNTO-PRIVADO", "CUERPO-PRIVADO", "0", "0", "0"], check=True, env=session.env(), stdout=subprocess.DEVNULL)
            H.wait_for(lambda: "TITULO-NUEVA" in seen() and "Mensajes" in seen(), "la canción nueva y quién avisó")
            time.sleep(3.5)  # longer than the wait before a lookup
            assert len(asked) == before, f"red con la sesión bloqueada: {asked[before:]}"
            assert looked().count("\n") == count, looked()
            shown = seen()
            for private in ("ASUNTO", "CUERPO", "CARATULA-NUEVA", "LETRA-PRIVADA"):
                assert private not in shown, (private, shown)
            print("ok  bloqueada: quién avisó y qué suena; ni red, ni letra, ni lo que dice el aviso", flush=True)

            session.ipc("locktest", "hide", "doble")
            H.wait_for(lambda: "Aplicación privada" in seen(), "un reproductor privado suena sin nombre")
            assert "NUEVA" not in seen(), seen()

            log = (session.logs / "qs.log").read_text(errors="replace")
            # Qt itself writes the address of an image that failed; the
            # diagnosis takes every address out (diagnose.rs, redact).
            log = "\n".join(line for line in log.splitlines() if "Error transferring" not in line)
            for private in ("TITULO", "ARTISTA", "ASUNTO", "CUERPO", "CARATULA", "LETRA"):
                assert private not in log, [line for line in log.splitlines() if private in line][:3]
            bad = [line for line in log.splitlines() if any(w in line for w in ("TypeError", "ReferenceError", "Binding loop", "is not a type"))]
            assert not bad, bad[:8]
        except AssertionError:
            print(seen(), asked, looked(), layers(), captures.exists() and captures.read_text(), (session.logs / "qs.log").read_text(errors="replace")[-1500:], sep="\n")
            raise
        finally:
            if player:
                player.terminate()
            session.stop()
            server.shutdown()
    print("PASS: con la sesión bloqueada no se ve nada privado ni se pide nada a la red")
    return 0


if __name__ == "__main__":
    sys.exit(main())
