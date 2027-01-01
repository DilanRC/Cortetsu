#!/usr/bin/env python3
"""When an Orbital wallpaper is really there, with the engine of the machine (7.2 F11).

Two local videos of one flat colour, made here. For each start: when its process
starts, when its surface is mapped (Hyprland's own event) and when the output
shows its colour (pixels). Then a file that is no video, and an engine that
is alive and draws nothing: neither may be said to play.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
import json
import os
import queue
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
import launcher_harness as H  # noqa: E402

ENGINE = Path("/opt/linux-wallpaperengine/linux-wallpaperengine")
NATIVE = ROOT / "dist/native/cortetsu-desktop-runtime"
ASSETS = Path.home() / ".local/share/Steam/steamapps/common/wallpaper_engine/assets"
COLOURS = {"teal": (0, 128, 128), "maroon": (128, 0, 0)}


def main() -> int:
    missing = [str(p) for p in (ENGINE, NATIVE, ASSETS) if not p.exists()]
    if missing:
        print(f"BLOCKED: falta {', '.join(missing)}", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="czf", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        videos = session.base / "videos"
        for name in (*COLOURS, "broken"):
            (videos / name).mkdir(parents=True)
            (videos / name / "project.json").write_text(json.dumps({"type": "video", "file": "a.mp4", "title": name}))
            if name in COLOURS:
                subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", f"color={name}:s=640x360:r=30:d=4", "-pix_fmt", "yuv420p",
                                videos / name / "a.mp4"], check=True)
        (videos / "broken/a.mp4").write_bytes(b"no es un video" * 4096)
        supervisor = None
        try:
            # The background of the shell would be over what is looked at.
            session.start_shell = lambda *_: None
            session.start(outputs=2)
            env = session.env()
            supervisor = subprocess.Popen(["dbus-run-session", "--", NATIVE, "cortetsu-orbital", "session"], env=env, cwd=session.base, text=True, bufsize=1,
                                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True)
            snapshots: queue.Queue = queue.Queue()
            last: dict = {}

            def read() -> None:
                for line in supervisor.stdout:
                    if line.startswith("{"):
                        snapshots.put(json.loads(line))
            threading.Thread(target=read, daemon=True).start()
            errors: list[dict] = []
            mapped: list[tuple[float, str]] = []

            def listen() -> None:
                with socket.socket(socket.AF_UNIX) as events:
                    events.connect(str(session.runtime / "hypr" / env["HYPRLAND_INSTANCE_SIGNATURE"] / ".socket2.sock"))
                    for line in events.makefile():
                        if line.startswith("openlayer>>linux-wallpaperengine"):
                            mapped.append((time.monotonic(), line.strip()))
            threading.Thread(target=listen, daemon=True).start()
            name = session.headless()[0]
            out = lambda: (last.get("outputs") or {}).get(name, {})  # noqa: E731

            def send(**message) -> None:
                supervisor.stdin.write(json.dumps(message) + "\n")
                supervisor.stdin.flush()

            def wait(test, what: str, seconds: float = 20) -> None:
                end = time.monotonic() + seconds
                while time.monotonic() < end:
                    if test():
                        return
                    try:
                        event = snapshots.get(timeout=0.2)
                    except queue.Empty:
                        send(op="heartbeat")
                        continue
                    if event.get("event") == "error":
                        errors.append(event)
                    if event.get("event") == "snapshot":
                        last.clear()
                        last.update(event)
                raise AssertionError(f"timeout: {what}: {out()} {errors[-2:]}")

            def pixel() -> tuple[int, int, int]:
                area = session.area(next(m for m in session.monitors() if m["name"] == name))
                shot = subprocess.run(["grim", "-t", "ppm", "-g", f"{area['x'] + 300},{area['y'] + 300} 4x4", "-"], env=env, capture_output=True, timeout=5).stdout
                return tuple(shot[-3:])

            def near(colour: str) -> bool:
                return all(abs(a - b) < 24 for a, b in zip(pixel(), COLOURS[colour]))

            def choice(project: str) -> dict:
                return {"location": str(videos / project), "muted": True, "fps": 30, "gpu": "integrated", "assets": str(ASSETS)}

            def begin(project: str) -> float:
                mapped.clear()
                wait(lambda: out().get("state") in ("stopped", "active", "error"), "en reposo")
                before = out().get("pid")
                send(op="apply", monitor=name, selection=choice(project))
                wait(lambda: out().get("state") == "preparing", f"{project}: preparando")
                send(op="covered", monitor=name, generation=out()["generation"])
                wait(lambda: out().get("pid") not in (None, before), f"{project}: motor iniciado")
                return time.monotonic()

            wait(lambda: name in (last.get("outputs") or {}), "la salida")
            for project in (*COLOURS, *COLOURS):
                started = begin(project)
                assert out()["state"] == "preparing", ("con proceso y sin superficie no es «activo»", out())
                seen: list[float] = []

                def watch() -> None:
                    while not seen and time.monotonic() < started + 20:
                        if near(project):
                            seen.append(time.monotonic())
                watcher = threading.Thread(target=watch, daemon=True)
                watcher.start()
                wait(lambda: out().get("state") == "applying", f"{project}: superficie")
                lifted = time.monotonic()
                # Lifting the cover now must uncover the picture, not its black.
                assert near(project), (project, pixel())
                send(op="revealed", monitor=name, generation=out()["generation"])
                wait(lambda: out().get("state") == "active", f"{project}: activo")
                watcher.join(5)
                surface, colour, cover = (round(1000 * (at - started)) for at in (mapped[0][0], seen[0], lifted))
                print(f"ok  {project}: desde el proceso, superficie a {surface} ms, imagen a {colour} ms, sin tapa a {cover} ms", flush=True)

            # What played goes on: the file is refused before anything changes.
            errors.clear()
            pid = out()["pid"]
            send(op="apply", monitor=name, selection=choice("broken"))
            wait(lambda: errors, "el vídeo roto se rechaza")
            assert errors[0]["code"] == "unreadable" and out()["pid"] == pid and out()["state"] == "active" and near("maroon"), (errors, out())
            print("ok  un archivo que no es un vídeo se rechaza y sigue el anterior", flush=True)

            # Alive and drawing nothing: the process is stopped as soon as it is there.
            begin("teal")
            os.kill(out()["pid"], signal.SIGSTOP)
            assert not mapped, "se paró tarde: ya había superficie"
            states, failed = set(), out()["generation"]

            def waiting() -> bool:
                states.add(out().get("state"))
                return any(e["code"] == "apply-reverted" for e in errors)
            wait(waiting, "un motor sin imagen se da por fallido", 25)
            assert not states & {"applying", "active"}, (states, mapped, errors, out())
            wait(lambda: out().get("state") == "preparing" and out()["generation"] > failed, "vuelve el anterior")
            send(op="covered", monitor=name, generation=out()["generation"])
            wait(lambda: out().get("state") == "applying", "el anterior tiene superficie")
            assert near("maroon"), pixel()
            print("ok  un motor vivo que no dibuja nunca es «activo», y vuelve el anterior", flush=True)
        finally:
            if supervisor:
                supervisor.stdin.close()
                try:
                    supervisor.wait(10)
                except subprocess.TimeoutExpired:
                    os.killpg(supervisor.pid, signal.SIGKILL)
            session.stop()
    print("PASS: un fondo de Orbital se da por puesto cuando su imagen está en la pantalla")
    return 0


if __name__ == "__main__":
    sys.exit(main())
