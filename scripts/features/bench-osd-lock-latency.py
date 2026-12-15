#!/usr/bin/env python3
"""First-frame latency of the OSD and the lock screen, in a nested Hyprland.

    python3 scripts/integration/ws2_run.py --workspace N LOG -- \\
        python3 scripts/features/bench-osd-lock-latency.py [--runs 12] [--max-osd-ms 60 --max-lock-ms 200]

The real shell runs in a throwaway nested compositor (see launcher_harness).
Only the bench's own copy of the composed runtime is patched: a probe at the
shell root triggers each surface from inside the process and stamps
`Date.now()` at the trigger and at every `frameSwapped` of the window that
draws it, so the figure is trigger -> first frame submitted, free of the cost
of spawning `qs ipc`. The lock surface is stamped from its own copy of
LockSurface.qml. No password is submitted (PAM is not touched, no faillock)
and the desktop session is never locked.

Scenarios (headless output, median of --runs triggers):
  osd-mini   volume/brightness reading, the default variant (Panels.qml, always instantiated)
  osd-full   the control centre (`Wrapper.show()`)
  lock       WlSessionLock request -> locked -> first frame of the surface

`frameSwapped` is the QtQuick render loop's swap, not the compositor's
presentation; it also waits for the output's frame callback, so on a 60 Hz
output it carries up to ~17 ms of pacing. Exits 1 above a threshold.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import statistics
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PROBE = """
import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "modules/lock"

Scope {
    id: root
    required property var lockScope
    property bool armed: false
    property int frames: 0
    property string kind: ""
    property var win: null

    function stamp(text: string): void { console.log("BENCH " + text + " t=" + Date.now()); }
    function panelsFor(name: string): var {
        return CortetsuShellState.components.find(entry => entry.screen?.name === name)?.component ?? null;
    }
    function mini(panels: var): var {
        return panels.children.find(child => child.objectName === "miniOsd") ?? null;
    }
    function arm(win: var, kind: string): void {
        root.win = win;
        root.kind = kind;
        root.frames = 0;
        root.armed = true;
        disarm.restart();
    }

    Connections {
        target: root.armed ? root.win : null
        function onFrameSwapped(): void {
            root.frames += 1;
            const panels = root.kind === "lock" ? null : root.panelsFor(root.kind.split(":")[1]);
            const progress = !panels ? "" : root.kind.startsWith("mini")
                ? (root.mini(panels)?.opacity ?? -1) : panels.osd.offsetScale;
            root.stamp("frame " + root.kind + " n=" + root.frames + " p=" + progress);
        }
    }
    Timer { id: disarm; interval: 700; onTriggered: root.armed = false }

    Connections {
        target: root.lockScope.lock
        function onLockedChanged(): void { root.stamp("locked " + root.lockScope.lock.locked); }
    }

    IpcHandler {
        target: "bench"
        function osdMini(screen: string): string {
            const panels = root.panelsFor(screen);
            if (!panels)
                return "no-panels";
            root.arm(panels.Window.window, "mini:" + screen);
            root.stamp("start mini:" + screen);
            panels.osd.showMini("brightness");
            return "ok";
        }
        function osdFull(screen: string): string {
            const panels = root.panelsFor(screen);
            if (!panels)
                return "no-panels";
            root.arm(panels.Window.window, "full:" + screen);
            root.stamp("start full:" + screen);
            panels.osd.show();
            return "ok";
        }
        function osdReset(screen: string): string {
            const panels = root.panelsFor(screen);
            if (!panels)
                return "no-panels";
            panels.osd.compactVisible = false;
            if (panels.screenState?.osd)
                panels.screenState.osd = false;
            return "ok";
        }
        function lockNow(): string {
            root.stamp("start lock");
            root.lockScope.requestLock();
            return "ok";
        }
        function unlockNow(): string {
            root.lockScope.lock.locked = false;
            return "ok";
        }
    }
}
"""

# Stamped by the bench's own copy of LockSurface.qml: creation and first frames.
LOCK_PATCH = """
    readonly property int benchCreated: { console.log("BENCH lock-created " + root.screen?.name + " t=" + Date.now()); return 0; }
    property int benchFrames: 0
    Timer { running: true; interval: 1; onTriggered: console.log("BENCH lock-loaded " + root.screen?.name + " t=" + Date.now()) }
    Connections {
        target: keyboardFocus.Window.window
        function onFrameSwapped(): void {
            root.benchFrames += 1;
            if (root.benchFrames <= 4)
                console.log("BENCH lock-frame " + root.screen?.name + " n=" + root.benchFrames + " t=" + Date.now());
        }
    }
"""

LINE = re.compile(r"BENCH (?P<what>.*?) t=(?P<t>\d+)")
PROGRESS = re.compile(r" p=(?P<p>-?[\d.e-]+)")


def instrument(shell_dir: Path) -> None:
    shell_dir = shell_dir.resolve()
    (shell_dir / "OsdLockProbe.qml").write_text(PROBE, encoding="utf-8")
    shell = shell_dir / "shell.qml"
    text = shell.read_text(encoding="utf-8")
    assert "Lock { id: lock }" in text, "shell.qml cambió: el sondeo necesita el Lock"
    shell.write_text(text.replace("Lock { id: lock }", "Lock { id: lock }\n    OsdLockProbe { lockScope: lock }"), encoding="utf-8")
    surface = shell_dir / "modules/lock/LockSurface.qml"
    source = surface.read_text(encoding="utf-8")
    marker = "    Component.onDestruction: unlockTransition.stop()"
    assert marker in source, "LockSurface.qml cambió: falta el ancla del sondeo"
    surface.write_text(source.replace(marker, LOCK_PATCH + marker), encoding="utf-8")
    # A card that builds its widgets after the first frame says when it is whole.
    card = shell_dir / "modules/lock/LockCard.qml"
    text = card.read_text(encoding="utf-8")
    if 'objectName: "lockDecor"' in text:
        card.write_text(text.replace('objectName: "lockDecor"', 'objectName: "lockDecor"\n        onLoaded: console.log("BENCH lock-decor " + Date.now() + " t=" + Date.now())', 1), encoding="utf-8")


def events(log: Path) -> list[tuple[str, int]]:
    found = []
    for line in log.read_text(errors="replace").splitlines():
        match = LINE.search(line)
        if match:
            found.append((match["what"], int(match["t"])))
    return found


def after(items: list[tuple[str, int]], start: int, prefix: str) -> int | None:
    return next((t for what, t in items if t >= start and what.startswith(prefix)), None)


def first_visible(items: list[tuple[str, int]], start: int, scenario: str) -> int | None:
    """First frame whose reading shows the surface (mini opacity > 0, full offset < 1).

    The frame stamped before the animation's first tick still shows the
    hidden state (p=0 / p=1); it is the previous frame, not the surface.
    """
    for what, t in items:
        if t < start or not what.startswith(f"frame {scenario} "):
            continue
        p = float(PROGRESS.search(what)["p"])
        if (p > 0) if scenario.startswith("mini") else (p < 1):
            return t
    return None


def summary(values: list[float]) -> dict:
    ordered = sorted(values)
    return {"n": len(ordered), "median": statistics.median(ordered), "min": ordered[0], "max": ordered[-1],
            "p90": ordered[min(len(ordered) - 1, int(len(ordered) * 0.9))]}


def rss_mib(pid: int) -> float:
    for line in Path(f"/proc/{pid}/status").read_text().splitlines():
        if line.startswith("VmRSS:"):
            return int(line.split()[1]) / 1024
    return 0.0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runs", type=int, default=12)
    # Measured 2026-12-04 in the nested harness: OSD 18-19 ms (one 60 Hz frame),
    # lock 90 ms (295 ms before the deferred scene). The limits leave ~2x for load.
    parser.add_argument("--max-osd-ms", type=float, default=60, help="fail if an OSD median exceeds this")
    parser.add_argument("--max-lock-ms", type=float, default=200, help="fail if the lock median exceeds this")
    parser.add_argument("--json", type=Path, help="write the raw results here")
    parser.add_argument("--keep-log", type=Path, help="copy the BENCH lines of the shell log here")
    args = parser.parse_args()
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland para anidar Hyprland")
        return 0
    if missing := H.missing_tools():
        print(f"SKIP: faltan {', '.join(missing)}")
        return 0
    result: dict = {}
    with tempfile.TemporaryDirectory(prefix="cz-bench-") as temporary:
        session = H.Session(Path(temporary))
        try:
            instrument(session.shell_dir)
            session.start(outputs=2)
            log = session.logs / "qs.log"
            screen = session.headless()[0]
            time.sleep(2.0)
            result["rss_mib_idle"] = round(rss_mib(session.shell.pid), 1)

            def call(method: str, *params: str) -> str:
                out = session.ipc("bench", method, *params)
                assert out.returncode == 0 and out.stdout.strip() == "ok", f"{method}: {out.stdout!r} {out.stderr!r}"
                return out.stdout.strip()

            def first_frame(scenario: str, trigger: str, reset) -> list[float]:
                latencies = []
                for run in range(args.runs + 1):  # the first trigger warms caches and is not counted
                    reset()
                    time.sleep(0.9)
                    call(trigger, screen)
                    time.sleep(0.9)
                    items = events(log)
                    start = max(t for what, t in items if what == f"start {scenario}:{screen}")
                    frame = first_visible(items, start, f"{scenario}:{screen}")
                    assert frame is not None, f"{scenario}: ningún fotograma con la superficie visible"
                    if run:
                        latencies.append(float(frame - start))
                return latencies

            result["osd-mini"] = summary(first_frame("mini", "osdMini", lambda: call("osdReset", screen)))
            result["osd-full"] = summary(first_frame("full", "osdFull", lambda: call("osdReset", screen)))
            call("osdReset", screen)
            result["rss_mib_after_osd"] = round(rss_mib(session.shell.pid), 1)

            locks, locked, created, loaded, decor = [], [], [], [], []
            for run in range(args.runs + 1):
                time.sleep(0.6)
                call("lockNow")
                H.wait_for(lambda: (session.hjson("locked") or {}).get("locked") is True, "bloqueo confirmado", timeout=20)
                time.sleep(1.2)
                items = events(log)
                start = max(t for what, t in items if what == "start lock")
                frame = after(items, start, f"lock-frame {screen} n=")
                assert frame is not None, "lock: ningún fotograma de la superficie"
                if run:
                    locks.append(float(frame - start))
                    locked.append(float(after(items, start, "locked true") - start))
                    created.append(float(after(items, start, f"lock-created {screen}") - start))
                    loaded.append(float(after(items, start, f"lock-loaded {screen}") - start))
                    if (whole := after(items, start, "lock-decor")) is not None:
                        decor.append(float(whole - start))
                call("unlockNow")
                H.wait_for(lambda: (session.hjson("locked") or {}).get("locked") is False, "desbloqueo", timeout=20)
            result["lock"] = summary(locks)
            result["lock-locked"] = summary(locked)
            result["lock-created"] = summary(created)
            result["lock-loaded"] = summary(loaded)
            if decor:
                result["lock-decor"] = summary(decor)
            result["rss_mib_after_lock"] = round(rss_mib(session.shell.pid), 1)
            bad = [line for line in log.read_text(errors="replace").splitlines()
                   if any(marker in line for marker in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign"))]
            assert not bad, "\n".join(bad[:10])
        finally:
            if args.keep_log and (session.logs / "qs.log").exists():
                args.keep_log.write_text("\n".join(line for line in (session.logs / "qs.log").read_text(errors="replace").splitlines()
                                                    if "BENCH" in line))
            session.stop()
    for key, value in result.items():
        print(f"{key}: {json.dumps(value)}")
    if args.json:
        args.json.write_text(json.dumps(result, indent=2))
    failed = []
    for key, limit in (("osd-mini", args.max_osd_ms), ("osd-full", args.max_osd_ms), ("lock", args.max_lock_ms)):
        if limit is not None and result[key]["median"] > limit:
            failed.append(f"{key} mediana {result[key]['median']} ms > {limit} ms")
    if failed:
        print("FAIL: " + "; ".join(failed))
        return 1
    print("PASS: latencia del primer fotograma medida")
    return 0


if __name__ == "__main__":
    sys.exit(main())
