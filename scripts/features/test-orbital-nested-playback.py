#!/usr/bin/env python3
"""Orbital plays a real animated wallpaper in a nested Hyprland.

The installed supervisor (`cortetsu-desktop-runtime cortetsu-orbital
session`) runs against a private nested Hyprland, with its own runtime and
state, and drives linux-wallpaperengine on that compositor's only output:

1. the snapshot names the nested output and the Almamu backend;
2. apply waits for the cover (this script answers `covered` as Background.qml
   would), the renderer maps its own layer surface on that output, and only
   then the output turns `active` (never before the surface);
3. a second apply while one is in flight is refused as `busy`;
4. stop returns the output to `stopped` and the renderer's surface goes;
5. closing stdin ends the supervisor and its renderer (no orphan);
6. two outputs with the same selection share one renderer process (Orbital
   2.2): changing one sends both back through the cover to active, locking
   leaves no renderer, unlocking brings one back, and the process goes with
   its last output.

Uses the first local Workshop project of each type it is given; nothing is
downloaded and Steam's folders are only read. Rendering is pinned to Mesa
(nested_gpu) so a suspended NVIDIA GPU stays asleep. Opens a nested window:
run it on a free workspace (scripts/integration/ws2_run.py) or with the
desktop idle.

    test-orbital-nested-playback.py [PROJECT_DIR...]
"""
from __future__ import annotations

import json
import os
import queue
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
from nested_gpu import MESA_ONLY, compositor_env  # noqa: E402

WORKSHOP = Path.home() / ".local/share/Steam/steamapps/workshop/content/431960"
# The supervisor finds them under HOME, which is private here.
ASSETS = Path.home() / ".local/share/Steam/steamapps/common/wallpaper_engine/assets"
CONFIG = 'hl.config({ animations = { enabled = false } })\n'


def runtime_binary() -> Path:
    override = os.environ.get("CORTETSU_ORBITAL_RUNTIME")
    if override:
        candidate = Path(override).resolve(strict=True)
        if not candidate.is_file() or not os.access(candidate, os.X_OK):
            raise SystemExit("CORTETSU_ORBITAL_RUNTIME must point to an executable")
        return candidate
    builds = sorted((Path.home() / ".local/share/cortetsu/helpers/builds").glob("helpers-[0-9a-f]*"),
                    key=lambda path: path.stat().st_mtime)
    for build in reversed(builds):
        candidate = build / "cortetsu-desktop-runtime"
        if candidate.is_file():
            return candidate
    raise SystemExit("SKIP: no installed cortetsu-desktop-runtime")


def project_of(kind: str) -> Path | None:
    for project in sorted(WORKSHOP.glob("*/project.json")):
        try:
            if str(json.loads(project.read_text(errors="replace")).get("type", "")).lower() == kind:
                return project.parent
        except ValueError:
            continue
    return None


def main() -> int:
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland para anidar Hyprland")
        return 0
    projects = [Path(arg) for arg in sys.argv[1:]] or [p for p in (project_of("video"), project_of("scene")) if p]
    if not projects:
        print("SKIP: no local Workshop project")
        return 0
    binary = runtime_binary()
    failures: list[str] = []

    def check(condition: bool, message: str) -> None:
        if not condition:
            failures.append(message)
            print("FAIL:", message, flush=True)

    with tempfile.TemporaryDirectory(prefix="czo", dir="/tmp") as tmp:
        base = Path(tmp)
        runtime = base / "r"
        runtime.mkdir(mode=0o700)
        (base / "cfg/hypr").mkdir(parents=True)
        (base / "cfg/hypr/hyprland.lua").write_text(CONFIG)
        parent = os.environ["WAYLAND_DISPLAY"]
        parent = parent if parent.startswith("/") else str(Path(os.environ["XDG_RUNTIME_DIR"]) / parent)
        env = {"HOME": str(base), "PATH": os.environ["PATH"], "LANG": "C.UTF-8", "XDG_RUNTIME_DIR": str(runtime),
               "XDG_CONFIG_HOME": str(base / "cfg"), "XDG_STATE_HOME": str(base / "state")}
        compositor = subprocess.Popen(["Hyprland"], cwd=base, env=compositor_env(dict(env, WAYLAND_DISPLAY=parent), base),
                                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        supervisor = None
        try:
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline and not (runtime / "hypr").is_dir():
                time.sleep(0.1)
            time.sleep(1)
            env["HYPRLAND_INSTANCE_SIGNATURE"] = next((runtime / "hypr").iterdir()).name
            env["WAYLAND_DISPLAY"] = next(p.name for p in runtime.iterdir() if p.name.startswith("wayland-") and not p.name.endswith(".lock"))
            env.update(MESA_ONLY)

            def layers() -> list[tuple[str, str, int]]:
                out = subprocess.run(["hyprctl", "layers", "-j"], env=env, text=True, capture_output=True, timeout=10).stdout
                found = []
                for monitor, data in json.loads(out or "{}").items():
                    for level, items in data.get("levels", {}).items():
                        for item in items:
                            found.append((monitor, item.get("namespace", ""), item.get("pid", 0)))
                return found

            # A private session bus: the renderer needs one, as on the desktop.
            # A damaged or newer orbital.json stops the supervisor with a
            # reason and is never rewritten.
            state_dir = base / "state" / "cortetsu"
            state_dir.mkdir(parents=True, exist_ok=True)
            for name, body in (("corrupt", "{not json"), ("version", '{"version": 99}'), ("unknown field", '{"version": 1, "surprise": true}')):
                (state_dir / "orbital.json").write_text(body)
                run = subprocess.run(["dbus-run-session", "--", str(binary), "cortetsu-orbital", "session"], env=env,
                                     input="", text=True, capture_output=True, timeout=15)
                check(run.returncode != 0 and "preserved" in run.stderr + run.stdout,
                      f"orbital.json {name}: the supervisor did not stop with a reason ({run.returncode}: {run.stderr.strip()[:160]})")
                check((state_dir / "orbital.json").read_text() == body, f"orbital.json {name} was rewritten")
            (state_dir / "orbital.json").unlink()
            print("OK persistence: damaged, newer and unknown files stop the supervisor and stay intact", flush=True)

            supervisor = subprocess.Popen(["dbus-run-session", "--", str(binary), "cortetsu-orbital", "session"], env=env, cwd=base,
                                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                          text=True, bufsize=1, start_new_session=True)
            events: queue.Queue = queue.Queue()
            threading.Thread(target=lambda: [events.put(json.loads(line)) for line in supervisor.stdout
                                             if line.strip().startswith("{")], daemon=True).start()

            def send(value: dict) -> None:
                supervisor.stdin.write(json.dumps(value) + "\n")
                supervisor.stdin.flush()

            last: dict = {}

            def wait(test, seconds: float, beat: bool = True) -> dict | None:
                end = time.monotonic() + seconds
                while time.monotonic() < end:
                    try:
                        event = events.get(timeout=0.5)
                    except queue.Empty:
                        if beat:
                            send({"op": "heartbeat"})
                        continue
                    if event.get("event") == "snapshot":
                        last.clear()
                        last.update(event)
                    elif os.environ.get("ORBITAL_TRACE"):
                        print("event", json.dumps(event)[:300], flush=True)
                    if event.get("event") == "error" and event.get("code") != "busy":
                        print("supervisor error:", event.get("code"), event.get("message"), flush=True)
                    if test(event):
                        return event
                return None

            snapshot = wait(lambda e: e.get("event") == "snapshot", 10)
            check(snapshot is not None, "no initial snapshot")
            outputs = snapshot["outputs"] if snapshot else {}
            monitor = next(iter(outputs)) if isinstance(outputs, dict) and outputs else None
            check(monitor is not None, f"the nested output is not listed: {outputs}")

            def output() -> dict:
                return (last.get("outputs") or {}).get(monitor, {})

            for project in projects:
                kind = json.loads((project / "project.json").read_text(errors="replace")).get("type", "?")
                send({"op": "apply", "monitor": monitor, "selection": {"location": str(project), "muted": True,
                                                                       "fps": 15, "gpu": "integrated", "assets": str(ASSETS)}})
                preparing = wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "preparing", 10)
                check(preparing is not None, f"{kind}: apply never entered preparing ({output()})")
                send({"op": "apply", "monitor": monitor, "selection": {"location": str(project), "assets": str(ASSETS)}})
                busy = wait(lambda e: e.get("event") == "error" and e.get("code") == "busy", 5)
                check(busy is not None, f"{kind}: a second apply in flight was not refused as busy")
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                # The renderer maps; then, as Background.qml does, lift the cover.
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") in ("applying", "error"), 20)
                check(output().get("state") == "applying", f"{kind}: the renderer's surface was not seen ({output().get('state')})")
                send({"op": "revealed", "monitor": monitor, "generation": output().get("generation")})
                active = wait(lambda e: e.get("event") == "snapshot" and output().get("state") in ("active", "error"), 25)
                if os.environ.get("ORBITAL_TRACE"):
                    print("trace layers", layers(), "pid", output().get("pid"), flush=True)
                    print("trace procs", subprocess.run(["pgrep", "-af", "linux-wallpaperengine"], text=True, capture_output=True).stdout, flush=True)
                phase = output().get("state")
                renderer = [l for l in layers() if l[1] == "linux-wallpaperengine"]
                if phase == "active":
                    check(len(renderer) == 1, f"{kind}: active without exactly one renderer surface ({renderer})")
                    print(f"OK {kind} {project.name}: active, surface mapped on {renderer[0][0]}", flush=True)
                else:
                    check(False, f"{kind} {project.name}: {phase} {output().get('error')}")
                if phase == "active" and project == projects[0] and os.environ.get("CORTETSU_ORBITAL_RUNTIME"):
                    send({"op": "diagnostics", "monitor": monitor})
                    diagnostic = wait(lambda e: e.get("event") == "diagnostics", 5)
                    check(diagnostic is not None and diagnostic["pid"] == output().get("pid")
                          and diagnostic["generation"] == output().get("generation")
                          and isinstance(diagnostic["devices"], dict), "diagnostics bind to the active renderer")
                    send({"op": "profile-save", "monitor": monitor, "name": "Export proof"})
                    saved = wait(lambda e: "Export proof" in e.get("preferences", {}).get("profiles", {}).get(monitor, {}), 5)
                    check(saved is not None, "profile is saved on the nested output")
                    exported = base / "orbital-profile.json"
                    send({"op": "profile-export", "monitor": monitor, "name": "Export proof", "path": str(exported)})
                    exported_event = wait(lambda e: e.get("event") == "profile-export", 5)
                    check(exported_event is not None and exported.is_file(), "profile export creates a regular file")
                    if exported.is_file():
                        profile = json.loads(exported.read_text())
                        profile["name"] = "Import proof"
                        imported = base / "orbital-import.json"
                        imported.write_text(json.dumps(profile))
                        send({"op": "profile-import", "monitor": monitor, "path": str(imported)})
                        imported_event = wait(lambda e: e.get("event") == "profile-import", 5)
                        check(imported_event is not None and output().get("state") == "active",
                              "profile import keeps the active renderer")
                        print("OK profile transfer: saved, exported and imported over the live IPC", flush=True)
                send({"op": "stop", "monitor": monitor})
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "stopped", 10)
                time.sleep(1.5)
                check(output().get("state") == "stopped", f"{kind}: stop left {output().get('state')}")
                if os.environ.get("ORBITAL_TRACE"):
                    print("trace after stop", layers(), subprocess.run(["pgrep", "-af", "linux-wallpaperengine"], text=True, capture_output=True).stdout, flush=True)
                gone = time.monotonic() + 5
                while time.monotonic() < gone and [l for l in layers() if l[1] == "linux-wallpaperengine"]:
                    time.sleep(0.25)
                check(not [l for l in layers() if l[1] == "linux-wallpaperengine"], f"{kind}: the renderer outlived stop")
                check(not renderer or not Path(f"/proc/{renderer[0][2]}").exists()
                      or "Z" in Path(f"/proc/{renderer[0][2]}/stat").read_text().split()[2], f"{kind}: the renderer process is still running")

            def play(project: Path) -> bool:
                send({"op": "apply", "monitor": monitor, "selection": {"location": str(project), "muted": True, "fps": 15,
                                                                       "gpu": "integrated", "assets": str(ASSETS)}})
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "preparing", 10)
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "applying", 20)
                send({"op": "revealed", "monitor": monitor, "generation": output().get("generation")})
                return wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "active", 10) is not None

            def settle_playback() -> bool:
                if not wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "preparing", 12, beat=False):
                    return False
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                if not wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "applying", 20, beat=False):
                    return False
                send({"op": "revealed", "monitor": monitor, "generation": output().get("generation")})
                return wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "active", 10, beat=False) is not None

            acked: set = set()

            def drive(names: list[str], seconds: float = 40) -> bool:
                """Answer the static cover for every named output, as Background.qml does, until all play."""
                end = time.monotonic() + seconds
                while time.monotonic() < end:
                    states = {}
                    for name in names:
                        out = (last.get("outputs") or {}).get(name, {})
                        states[name] = out.get("state")
                        step = {"preparing": "covered", "applying": "revealed"}.get(out.get("state"))
                        if step and (name, out.get("generation"), step) not in acked:
                            acked.add((name, out.get("generation"), step))
                            send({"op": step, "monitor": name, "generation": out.get("generation")})
                    if all(state == "active" for state in states.values()):
                        return True
                    wait(lambda e: e.get("event") == "snapshot", 1.0)
                return False

            def renderer_pids() -> set[int]:
                return {pid for _, namespace, pid in layers() if namespace == "linux-wallpaperengine"}

            if len(projects) >= 2:
                def context(name: str, profile: str = "", hold: bool = False) -> None:
                    send({"op": "heartbeat", "hold": hold, "context": {
                        "id": name, "profiles": {monitor: profile} if profile else {}
                    }})

                def settle_context() -> bool:
                    if not wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "preparing", 12):
                        return False
                    send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                    if not wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "applying", 20):
                        return False
                    send({"op": "revealed", "monitor": monitor, "generation": output().get("generation")})
                    return wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "active", 10) is not None

                check(play(projects[1]), "could not prepare contextual wallpaper")
                send({"op": "profile-save", "monitor": monitor, "name": "Contextual"})
                check(wait(lambda e: "Contextual" in e.get("preferences", {}).get("profiles", {}).get(monitor, {}), 10)
                      is not None, "contextual profile was not saved")
                check(play(projects[0]), "could not prepare baseline wallpaper")
                baseline = last["preferences"]["monitors"][monitor]
                context("focus", "Contextual")
                check(settle_context(), "focus wallpaper did not start")
                check(last["preferences"]["monitors"][monitor] == baseline, "context overwrote durable baseline")
                previous_pid = output().get("pid")
                previous_generation = output().get("generation")
                context("normal", "Contextual")
                transition = wait(lambda e: e.get("event") == "snapshot"
                                  and output().get("generation") != previous_generation, 2.0)
                check(transition is None and output().get("pid") == previous_pid,
                      "same effective context restarted its renderer")
                context("")
                check(settle_context(), "deactivating did not restore baseline wallpaper")
                check(output().get("selection") == baseline, "restored the wrong selection")

                context("focus", "Contextual")
                check(settle_context(), "context did not reactivate")
                send({"op": "profile-apply", "monitor": monitor, "name": "Contextual"})
                manual = wait(lambda e: e.get("event") == "context-manual", 10)
                check(manual is not None and manual.get("monitor") == monitor, "no manual override was reported")
                previous_pid = output().get("pid")
                context("")
                wrong = wait(lambda e: e.get("event") == "snapshot"
                             and output().get("pid") != previous_pid, 2.0)
                check(wrong is None, "deactivating replaced the manual wallpaper")
                print("OK contexts: baseline restoration, matching renderer, manual override", flush=True)

                # A manual change that fails while a context holds the monitor
                # goes back to the context's wallpaper, without leaving it.
                context("gaming", "Contextual")
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "active", 5)
                held = output().get("selection")
                send({"op": "apply", "monitor": monitor, "selection": {"location": str(projects[0]), "muted": True,
                                                                       "fps": 15, "gpu": "integrated", "assets": str(ASSETS)}})
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "preparing", 10)
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                spawned = wait(lambda e: e.get("event") == "snapshot" and output().get("pid")
                               and output().get("state") in ("preparing", "applying"), 15)
                check(spawned is not None, f"the manual change never spawned ({output()})")
                if spawned:
                    os.kill(output()["pid"], 9)
                reverted = wait(lambda e: e.get("event") == "error" and e.get("code") == "apply-reverted", 15)
                check(reverted is not None, f"a failed manual change was not reverted ({output()})")
                check(settle_context(), f"the context wallpaper did not come back ({output()})")
                check(output().get("selection") == held and output().get("state") == "active",
                      f"after the failed change the monitor plays {output().get('selection')} ({output().get('state')})")
                if reverted is not None and output().get("selection") == held and output().get("state") == "active":
                    print("OK context + failed manual change: the context wallpaper came back without leaving the context", flush=True)

                send({"op": "stop", "monitor": monitor})
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "stopped", 10)
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                wait(lambda e: e.get("event") == "snapshot" and not output().get("pid"), 8)

            # kill -9 of the renderer: restarted twice within 120 s, then an
            # error and the static wallpaper. Only our own renderer's PID.
            check(play(projects[0]), "could not start the renderer for the crash test")
            for attempt in (1, 2, 3):
                pid = output().get("pid")
                check(bool(pid), f"crash {attempt}: no renderer PID")
                if not pid:
                    break
                os.kill(pid, 9)
                if attempt < 3:
                    # The restart is a new apply: cover, renderer, reveal.
                    back = wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "preparing", 20)
                    check(back is not None, f"crash {attempt}: the renderer was not restarted ({output()})")
                    send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                    wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "applying", 20)
                    send({"op": "revealed", "monitor": monitor, "generation": output().get("generation")})
                    again = wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "active", 10)
                    check(again is not None and output().get("restarts") == attempt,
                          f"crash {attempt}: not active again with {attempt} restart(s) ({output()})")
                else:
                    failed = wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "error", 20)
                    check(failed is not None and "restart limit" in str(output().get("error")),
                          f"the third crash did not end in the restart-limit error ({output()})")
            if not [f for f in failures if f.startswith("crash") or "third crash" in f]:
                print("OK crash: two restarts, then the restart-limit error", flush=True)

            # Another client presenting the wallpaper: refused, and left alone.
            # Launched the way a user or another tool would, not through Orbital.
            almamu = Path("/opt/linux-wallpaperengine")
            foreign = subprocess.Popen(["dbus-run-session", "--", str(almamu / "linux-wallpaperengine"),
                                        "--screen-root", monitor, "--bg", str(projects[0]), "--layer", "background",
                                        "--fps", "5", "--hwdec", "no", "--silent", "--disable-mouse", "--assets-dir", str(ASSETS)],
                                       env=dict(env, LD_LIBRARY_PATH=str(almamu / "lib"), XDG_SESSION_TYPE="wayland"), cwd=almamu,
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            try:
                seen = time.monotonic() + 20
                # Its surface: the engine's namespace, not a PID of the supervisor's.
                def theirs():
                    return [l for l in layers() if l[1] == "linux-wallpaperengine"]
                while time.monotonic() < seen and not theirs():
                    time.sleep(0.5)
                check(bool(theirs()), "the foreign renderer never mapped")
                send({"op": "apply", "monitor": monitor, "selection": {"location": str(projects[0]), "assets": str(ASSETS)}})
                refused = wait(lambda e: e.get("event") == "error" and e.get("code") == "foreign-owner", 10)
                check(refused is not None, "a foreign owner was not refused")
                check(output().get("state") != "preparing", "the supervisor began a transition over a foreign owner")
                time.sleep(1)
                check(foreign.poll() is None and bool(theirs()), "the supervisor touched the foreign renderer")
                if not [f for f in failures if "foreign" in f]:
                    print("OK foreign owner: refused, its process untouched", flush=True)
            finally:
                # Its own session (start_new_session): the group is ours alone.
                os.killpg(foreign.pid, 9)
                foreign.wait(timeout=10)
            gone = time.monotonic() + 5
            while time.monotonic() < gone and [l for l in layers() if l[1] == "linux-wallpaperengine"]:
                time.sleep(0.25)

            # A monitor that goes away while playing gets its wallpaper back
            # when it returns in the same session (a virtual output here).
            if play(projects[0]):
                hyprctl_out = lambda *args: subprocess.run(["hyprctl", "output", *args], env=env, capture_output=True, text=True, timeout=10)
                created = hyprctl_out("create", "headless", "QA-1").returncode == 0
                if created:
                    end = time.monotonic() + 10
                    while time.monotonic() < end and "QA-1" not in (last.get("outputs") or {}):
                        wait(lambda e: e.get("event") == "snapshot", 3)
                    # restoreOnStart off, as after a Stop: coming back in the
                    # session must not depend on it.
                    send({"op": "apply", "monitor": "QA-1", "selection": {"location": str(projects[0]), "muted": True, "fps": 15, "gpu": "integrated", "assets": str(ASSETS), "restoreOnStart": False}})
                    other = lambda: (last.get("outputs") or {}).get("QA-1", {})
                    # Same selection as the first output: they share a renderer, so
                    # the first one goes back through the cover with it.
                    check(drive([monitor, "QA-1"]), f"the second output did not play ({other()})")
                    hyprctl_out("remove", "QA-1")
                    wait(lambda e: e.get("event") == "snapshot" and "QA-1" not in (last.get("outputs") or {}), 15)
                    # Its process served the removed output: the first restarts alone.
                    check(drive([monitor]), "removing the second output left the first without a wallpaper")
                    hyprctl_out("create", "headless", "QA-1")
                    back = wait(lambda e: e.get("event") == "snapshot" and other().get("state") == "preparing", 20)
                    check(back is not None, f"a returning output did not get its wallpaper back ({other()})")
                    if back:
                        check(drive([monitor, "QA-1"]), f"the returning output is not playing ({other()})")
                    hyprctl_out("remove", "QA-1")
                    if not [f for f in failures if "output" in f]:
                        print("OK reconnect: a returning output plays its wallpaper again; the other is untouched", flush=True)
                else:
                    print("SKIP reconnect: this Hyprland cannot create a virtual output", flush=True)

            # Orbital 2.2: outputs with the same global options share a process.
            # The first output plays; a second one with the same selection
            # joins it (both go through the cover), whatever the order.
            check(output().get("state") == "active" or play(projects[0]), f"sharing: no renderer playing ({output()})")
            if subprocess.run(["hyprctl", "output", "create", "headless", "QA-2"], env=env, capture_output=True, text=True, timeout=10).returncode == 0:
                second = lambda: (last.get("outputs") or {}).get("QA-2", {})
                both = [monitor, "QA-2"]
                end = time.monotonic() + 10
                while time.monotonic() < end and "QA-2" not in (last.get("outputs") or {}):
                    wait(lambda e: e.get("event") == "snapshot", 3)
                shared = {"location": str(projects[0]), "muted": True, "fps": 15, "gpu": "integrated", "assets": str(ASSETS)}
                send({"op": "apply", "monitor": "QA-2", "selection": dict(shared, restoreOnStart=False)})
                check(drive(both), f"sharing: both outputs did not reach active ({output().get('state')}, {second().get('state')})")
                pids = renderer_pids()
                check(len(pids) == 1 and output().get("pid") == second().get("pid") in pids,
                      f"sharing: two outputs with one selection did not share one renderer ({pids}, {output().get('pid')}, {second().get('pid')})")
                check({m for m, ns, _ in layers() if ns == "linux-wallpaperengine"} == set(both),
                      "sharing: the shared renderer does not present on both outputs")
                shared_pid = output().get("pid")
                # Changing one: both leave the shared process and come back active.
                send({"op": "apply", "monitor": "QA-2", "selection": dict(shared, fps=30, restoreOnStart=False)})
                wait(lambda e: e.get("event") == "snapshot" and second().get("state") == "preparing", 10)
                check(drive(both), f"sharing: changing one did not bring both back to active ({output().get('state')}, {second().get('state')})")
                pids = renderer_pids()
                check(len(pids) == 2 and shared_pid not in pids and output().get("pid") != second().get("pid"),
                      f"sharing: different options did not end in two renderers ({pids})")
                # Equal again: both rejoin one process.
                send({"op": "apply", "monitor": "QA-2", "selection": dict(shared, restoreOnStart=False)})
                wait(lambda e: e.get("event") == "snapshot" and second().get("state") == "preparing", 10)
                check(drive(both), "sharing: matching again did not bring both back to active")
                check(len(renderer_pids()) == 1 and output().get("pid") == second().get("pid"),
                      f"sharing: matching again did not share one renderer ({renderer_pids()})")
                # Locked: no renderer at all; unlocked: one again.
                send({"op": "heartbeat", "locked": True})
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "paused" and second().get("state") == "paused", 8, beat=False)
                for name in both:
                    send({"op": "covered", "monitor": name, "generation": (last.get("outputs") or {}).get(name, {}).get("generation")})
                wait(lambda e: e.get("event") == "snapshot" and not output().get("pid") and not second().get("pid"), 8, beat=False)
                time.sleep(1)
                check(not renderer_pids(), f"sharing: a renderer survived the lock ({renderer_pids()})")
                send({"op": "heartbeat", "locked": False})
                wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "preparing" and second().get("state") == "preparing", 10)
                check(drive(both), "sharing: unlocking did not bring both outputs back")
                if os.environ.get("ORBITAL_TRACE"):
                    print("trace unlock", {n: {k: (last.get("outputs") or {}).get(n, {}).get(k) for k in ("state", "pid", "generation")} for n in both}, layers(), flush=True)
                check(len(renderer_pids()) == 1, f"sharing: unlocking did not start one renderer ({renderer_pids()})")
                # The process goes with its last output.
                own = output().get("pid")
                for name in both:
                    send({"op": "stop", "monitor": name})
                stopped = time.monotonic() + 10
                while time.monotonic() < stopped:
                    for name in both:
                        out = (last.get("outputs") or {}).get(name, {})
                        if out.get("state") == "stopped" and not out.get("covered") and (name, out.get("generation"), "c") not in acked:
                            acked.add((name, out.get("generation"), "c"))
                            send({"op": "covered", "monitor": name, "generation": out.get("generation")})
                    gone_now = not renderer_pids() and not (own and Path(f"/proc/{own}").exists()
                                                            and "Z" not in Path(f"/proc/{own}/stat").read_text().split()[2])
                    if gone_now and all((last.get("outputs") or {}).get(n, {}).get("state") == "stopped" for n in both):
                        break
                    wait(lambda e: e.get("event") == "snapshot", 0.5)
                check(not renderer_pids(), f"sharing: stopping both left a renderer surface ({renderer_pids()})")
                check(not own or not Path(f"/proc/{own}").exists() or "Z" in Path(f"/proc/{own}/stat").read_text().split()[2],
                      "sharing: the shared process outlived its last output")
                subprocess.run(["hyprctl", "output", "remove", "QA-2"], env=env, capture_output=True, text=True, timeout=10)
                wait(lambda e: e.get("event") == "snapshot" and "QA-2" not in (last.get("outputs") or {}), 15)
                if not [f for f in failures if f.startswith("sharing")]:
                    print("OK sharing: one renderer for two outputs, both restarted when one changes, none while locked, gone with the last output", flush=True)
            else:
                print("SKIP sharing: this Hyprland cannot create a virtual output", flush=True)

            # A locked session stops the renderer (static cover) and unlocking
            # brings it back. A bare heartbeat means "unlocked", so the waits
            # here send none of their own.
            started = output().get("state") == "active" or play(projects[0])
            check(started, f"locked: no renderer playing to lock ({output()})")
            if started:
                send({"op": "heartbeat", "locked": True})
                paused = wait(lambda e: e.get("event") == "snapshot" and output().get("state") == "paused", 8, beat=False)
                check(paused is not None and output().get("pauseReason") == "locked",
                      f"locking did not pause with reason locked ({output()})")
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                wait(lambda e: e.get("event") == "snapshot" and not output().get("pid"), 8, beat=False)
                check(not output().get("pid"), "the renderer survived the lock")
                send({"op": "heartbeat", "locked": True})
                time.sleep(4)
                check(not output().get("pid"), "the renderer came back while still locked")
                send({"op": "heartbeat", "locked": False})
                check(settle_playback(), f"unlocking did not bring the wallpaper back ({output()})")
                if not [f for f in failures if "lock" in f]:
                    print("OK locked: renderer stopped while locked, restarted on unlock", flush=True)

            # A game and the lock, in both orders: whoever leaves first brings
            # nothing back, the last one brings one renderer, once.
            free = {"op": "heartbeat", "locked": False, "game": False}
            check(output().get("state") == "active", f"pauses: nothing is playing to be paused ({output()})")
            for first, second_cause in (("locked", "game"), ("game", "locked")) if output().get("state") == "active" else ():
                send({**free, first: True})
                wait(lambda e: output().get("state") == "paused", 8, beat=False)
                send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                for _ in range(2):
                    send({"op": "heartbeat", "locked": True, "game": True})
                    wait(lambda e: set(output().get("pauseReasons") or []) == {"locked", "game"} and not output().get("pid"), 8, beat=False)
                check(set(output().get("pauseReasons") or []) == {"locked", "game"}, f"pauses {first} first: both causes are kept ({output()})")
                send({**free, second_cause: True})
                wait(lambda e: output().get("pauseReasons") == [second_cause], 8, beat=False)
                time.sleep(2)
                check(output().get("pauseReasons") == [second_cause] and not renderer_pids(), f"pauses {first} first: one cause is left and it still holds ({output()})")
                starts = set()
                def note(_event):
                    if output().get("state") == "preparing":
                        starts.add(output().get("generation"))
                    return False
                send(free)
                back = wait(lambda e: note(e) or output().get("state") == "preparing", 12, beat=False)
                if back:
                    send({"op": "covered", "monitor": monitor, "generation": output().get("generation")})
                    wait(lambda e: note(e) or output().get("state") == "applying", 20, beat=False)
                    send({"op": "revealed", "monitor": monitor, "generation": output().get("generation")})
                    wait(lambda e: note(e) or output().get("state") == "active", 10, beat=False)
                check(output().get("state") == "active", f"pauses {first} first: it does not come back ({output()})")
                send(free)
                wait(note, 2, beat=False)
                check(len(starts) == 1 and len(renderer_pids()) == 1, f"pauses {first} first: one start, not {starts}, {renderer_pids()}")
            if not [f for f in failures if f.startswith("pauses")]:
                print("OK pauses: lock and game in both orders, one start when the last one leaves", flush=True)

            # EOF: the supervisor leaves and takes its renderers with it.
            play(projects[0])
            own = output().get("pid")
            check(output().get("state") == "active" and bool(own), f"the last apply did not play ({output()})")
            supervisor.stdin.close()
            supervisor.wait(timeout=10)
            gone = time.monotonic() + 5
            while time.monotonic() < gone and [l for l in layers() if l[1] == "linux-wallpaperengine"]:
                time.sleep(0.25)
            check(not [l for l in layers() if l[1] == "linux-wallpaperengine"], "a renderer surface survived the supervisor")
            check(not own or not Path(f"/proc/{own}").exists() or "Z" in Path(f"/proc/{own}/stat").read_text().split()[2],
                  "the renderer process survived the supervisor")
        finally:
            if supervisor and supervisor.poll() is None:
                supervisor.kill()
            if supervisor and supervisor.stderr:
                tail = supervisor.stderr.read()[-2000:]
                if tail.strip():
                    print("supervisor stderr:", tail, flush=True)
            compositor.terminate()
            try:
                compositor.wait(timeout=10)
            except subprocess.TimeoutExpired:
                compositor.kill()
    if failures:
        print(f"FAIL: {len(failures)} Orbital playback checks")
        return 1
    print(f"PASS: Orbital plays {', '.join(p.name for p in projects)} in a nested Hyprland: cover first, one renderer surface, busy refused, two crash restarts then the limit, a returning output restored, a foreign owner refused and left alone, two outputs with one selection share one renderer, damaged or newer preferences kept, stop and EOF leave nothing behind")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
