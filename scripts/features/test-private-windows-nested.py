#!/usr/bin/env python3
"""Nested Hyprland: a private application is black for the portal, and only it.

The real xdg-desktop-portal-hyprland shares an output through a
PipeWire of the test's own, and a frame is read as any application would. The
shell marks and unmarks the application the way Settings does.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
CORTETSU_TEST_SHOT=/path/prefix keeps the frames and the Overview.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PORTAL = "/usr/lib/xdg-desktop-portal-hyprland"
# What a pattern would read as something else, and an accent.
PRIVATE, PUBLIC = "Prueba (año) 1.0+", "Prueba (año) 1x0+"
COLOURS = {PRIVATE: (160, 32, 32), PUBLIC: (32, 32, 160)}

HOOK = '''
    IpcHandler {
        target: "privacy"
        function set(wanted: string): void {
            CortetsuConfig.privateApps = JSON.parse(wanted).apps;
            CortetsuConfig.save();
        }
        function applied(): string {
            return `${HyprWindowStyle.state} ${HyprWindowStyle.applied === HyprWindowStyle.wanted} ${CortetsuConfig.saveState}`;
        }
    }
'''

# One frame through the portal's own interface, as xdg-desktop-portal asks it.
CLIENT = '''
import subprocess, sys
import dbus
bus = dbus.SessionBus()
cast = dbus.Interface(bus.get_object("org.freedesktop.impl.portal.desktop.hyprland", "/org/freedesktop/portal/desktop"),
                      "org.freedesktop.impl.portal.ScreenCast")
path = "/org/freedesktop/portal/desktop/{}/prueba/t" + sys.argv[2]
request, session = dbus.ObjectPath(path.format("request")), dbus.ObjectPath(path.format("session"))
none = dbus.Dictionary({}, signature="sv")
assert cast.CreateSession(request, session, "prueba", none)[0] == 0, "CreateSession"
assert cast.SelectSources(request, session, "prueba", dbus.Dictionary({"types": dbus.UInt32(3)}, signature="sv"))[0] == 0, "SelectSources"
code, result = cast.Start(request, session, "prueba", "", none)
assert code == 0 and result["streams"], "Start"
node = int(result["streams"][0][0])
subprocess.run(["gst-launch-1.0", "-q", "pipewiresrc", f"path={node}", "num-buffers=8", "!", "videoconvert", "!",
                "video/x-raw,format=RGB", "!", "filesink", f"location={sys.argv[1]}"], check=True, timeout=25)
'''


def main() -> int:
    missing = [tool for tool in ("pipewire", "wireplumber", "gst-launch-1.0", "kitty", PORTAL) if not shutil.which(tool)]
    if missing:
        print(f"BLOCKED: falta {', '.join(missing)}", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="czv", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        main_file = session.shell_dir.resolve() / "shell.qml"
        text = main_file.read_text()
        assert "    ServiceLoader {}\n" in text
        main_file.write_text("import Quickshell.Io\n" + text.replace("    ServiceLoader {}\n", "    ServiceLoader {}\n" + HOOK, 1))
        choice = session.base / "choice"
        picker = session.base / "bin/test-picker"
        picker.write_text(f'#!/bin/sh\ncat "{choice}"\n')
        picker.chmod(0o755)
        conf = session.home / ".config/hypr/xdph.conf"
        conf.unlink(missing_ok=True)
        conf.write_text("screencopy {\n    custom_picker_binary = test-picker\n}\n")
        helpers = []
        try:
            session.start(outputs=2)
            output = session.headless()[0]
            session.focus_monitor(output)
            for name, colour in COLOURS.items():
                # It writes all the time: a still window sends no frames.
                session.extra_clients.append(subprocess.Popen(
                    ["kitty", "--config", "NONE", "-o", "background=#%02x%02x%02x" % colour, "--class", name,
                     "sh", "-c", "while :; do printf '\\r%s' $(date +%N); sleep 0.1; done"],
                    env=session.env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True))
                H.wait_for(lambda: any(c["class"] == name for c in session.hjson("clients") or []), name)
            log = (session.logs / "portal.log").open("w")
            assert session.shell.poll() is None, (session.logs / "qs.log").read_text()[-2000:]
            for command in (["pipewire"], ["wireplumber", "-p", "policy"], [PORTAL, "-v"]):
                helpers.append(subprocess.Popen(command, env=session.env(), stdout=log, stderr=subprocess.STDOUT, start_new_session=True))
                time.sleep(1.5)
                assert helpers[-1].poll() is None, f"{command[0]}: {(session.logs / 'portal.log').read_text()[-1500:]}"
            monitor = next(m for m in session.monitors() if m["name"] == output)
            taken = 0

            def frame(title: str) -> bytes:
                nonlocal taken
                taken += 1
                choice.write_text(f"[SELECTION]/screen:{output}\n")
                target = session.base / f"frame{taken}.rgb"
                done = subprocess.run([sys.executable, "-c", CLIENT, str(target), str(taken)], env=session.env(),
                                      text=True, capture_output=True, timeout=40)
                assert done.returncode == 0 and target.is_file(), (done.stderr[-1500:], (session.logs / "portal.log").read_text()[-2500:])
                # The last of the frames, whole: three bytes a pixel.
                size = monitor["width"] * monitor["height"] * 3
                pixels = target.read_bytes()[-size:]
                assert len(pixels) == size, (len(pixels), size)
                if os.environ.get("CORTETSU_TEST_SHOT"):
                    subprocess.run(["magick", "-size", f"{monitor['width']}x{monitor['height']}", "-depth", "8", "rgb:-",
                                    f"{os.environ['CORTETSU_TEST_SHOT']}-{title}.png"], input=pixels, check=True)
                return pixels

            def pixel(pixels: bytes, x: int, y: int) -> tuple:
                at = (y * monitor["width"] + x) * 3
                return tuple(pixels[at:at + 3])

            def seen(title: str) -> dict:
                """The colour at the centre of each window, in a frame of the shared output."""
                image = frame(title)
                return {c["class"]: pixel(image, c["at"][0] - monitor["x"] + c["size"][0] // 2, c["at"][1] - monitor["y"] + c["size"][1] // 2)
                        for c in session.hjson("clients") if c["class"] in COLOURS}

            def like(colour: tuple, wanted: tuple) -> bool:
                return max(abs(a - b) for a, b in zip(colour, wanted)) <= 24

            def mark(*apps: str) -> None:
                # An object: `qs ipc` takes the brackets off an argument that is a list.
                asked = session.ipc("privacy", "set", json.dumps({"apps": apps}))
                assert asked.returncode == 0 and not asked.stdout.strip(), asked
                H.wait_for(lambda: session.ipc("privacy", "applied").stdout.strip() == "applied true saved", "Hyprland con la lista nueva")

            before = seen("antes")
            assert all(like(before[name], COLOURS[name]) for name in COLOURS), before
            mark(PRIVATE)
            after = seen("privada")
            assert after[PRIVATE] == (0, 0, 0), after
            assert like(after[PUBLIC], COLOURS[PUBLIC]), after
            print("la salida compartida: la privada en negro, la otra igual")
            mark()
            again = seen("despues")
            assert all(like(again[name], COLOURS[name]) for name in COLOURS), again
            print("al desmarcarla se vuelve a ver")

            # A comma lost from preferences.json by hand does not uncover it.
            mark(PRIVATE)
            preferences = session.home / ".config/cortetsu/preferences.json"
            kept = preferences.read_text()
            preferences.write_text(kept.replace(",", "", 1))
            session.hyprctl("reload", "config-only")
            time.sleep(0.5)
            broken = seen("roto")
            preferences.write_text(kept)
            assert broken[PRIVATE] == (0, 0, 0), broken
            print("con preferences.json roto sigue en negro")

            # Cortetsu's own previews ask for the public one only: nobody reads a refusal.
            session.ipc("overview", "open")
            time.sleep(1.5)
            if os.environ.get("CORTETSU_TEST_SHOT"):
                subprocess.run(["grim", "-o", output, f"{os.environ['CORTETSU_TEST_SHOT']}-overview.png"], env=session.env(), timeout=10)
            session.ipc("overview", "close")
            wrong = [line for line in (session.logs / "qs.log").read_text(errors="replace").splitlines()
                     if any(word in line for word in ("TypeError", "ReferenceError"))]
            assert not wrong, wrong[:5]
        finally:
            for helper in reversed(helpers):
                helper.terminate()
                try:
                    helper.wait(5)
                except subprocess.TimeoutExpired:
                    helper.kill()
            session.stop()
    print("PASS: la aplicación marcada sale en negro por el portal, solo ella, y vuelve al desmarcarla")
    return 0


if __name__ == "__main__":
    sys.exit(main())
