#!/usr/bin/env python3
"""Nested Hyprland: a hundred openings of Hardware and Settings leave nothing behind.

The real shell, two outputs and the real read-only hardware probe. After every
block the sampling services must have no consumer, no helper may survive its
view, and memory must have stopped growing. Then the output that shows Hardware
goes away with it open, and a folder of large, broken and forbidden pictures is
walked three times.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
CORTETSU_CYCLES_JSON=FILE keeps the readings.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

KEY_UP = 103
CYCLES = int(os.environ.get("CORTETSU_CYCLES", "100"))
SERVICES = ("Cpu", "Memory", "Gpu", "Storage", "NetworkUsage", "Lyrics")
PROBE = '''
    IpcHandler {
        target: "cyclestest"
        function consumers(): string { return JSON.stringify([%s]); }
        function shown(): int { return CortetsuGlass.grounds.filter(ground => ground.visible).length; }
        function collect(): void { gc(); }
        // Pictures of the wall folder kept now: how many and their decoded bytes.
        function decoded(): string {
            let count = 0, bytes = 0;
            function walk(item: var): void {
                if (String(item.source ?? "").includes("/muro-") && item.status === Image.Ready && item.paintedWidth !== undefined) {
                    count++;
                    bytes += item.implicitWidth * item.implicitHeight * 4;
                }
                for (const child of item.children ?? []) walk(child);
            }
            for (const ground of CortetsuGlass.grounds) if (ground.Window.window?.title === "Orbital de Cortetsu") { walk(ground.Window.window.contentItem); break; }
            return JSON.stringify([count, Math.round(bytes / 1024)]);
        }
    }
''' % ", ".join(f"{name}.consumers" for name in SERVICES)


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="czy", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve()
        text = (shell / "shell.qml").read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
        assert PROBE in text
        for line in ("import QtQuick", 'import "theme"', "import Quickshell.Io", 'import "modules"', 'import "services"'):
            if line not in text:
                text = line + "\n" + text
        (shell / "shell.qml").write_text(text)
        local = session.home / ".local/bin"
        local.mkdir(parents=True)
        (local / "cortetsu-hardware-probe").symlink_to(H.REPO / "dist/native/cortetsu-hardware-probe")

        walls = session.home / "Imágenes/Wallpapers"
        walls.mkdir(parents=True, exist_ok=True)
        subprocess.run(["magick", "-size", "3840x2160", "plasma:fractal", "-quality", "85", str(walls / "muro-00.jpg")], check=True, timeout=60)
        for index in range(1, 24):
            (walls / f"muro-{index:02}.jpg").write_bytes((walls / "muro-00.jpg").read_bytes())
        (walls / "muro-rota.jpg").write_bytes((walls / "muro-00.jpg").read_bytes()[:900])
        (walls / "muro-denegada.jpg").write_bytes((walls / "muro-00.jpg").read_bytes())
        (walls / "muro-denegada.jpg").chmod(0)

        def call(target: str, *method: str) -> str:
            result = session.ipc(target, *method)
            assert result.returncode == 0, (target, method, result.stderr)
            return result.stdout.strip()

        def helpers() -> list[str]:
            """What the shell runs now, by name."""
            out = subprocess.run(["ps", "--ppid", str(session.shell.pid), "-o", "comm="], capture_output=True, text=True).stdout
            return sorted(out.split())

        def own() -> float:
            # Not Pss: the libraries are split among the shells running, and it
            # jumps 20 MiB here when another one closes. Swap is still ours.
            rollup = dict(line.split()[:2] for line in Path(f"/proc/{session.shell.pid}/smaps_rollup").read_text().splitlines()[1:])
            return round(sum(int(rollup[key]) for key in ("Pss_Anon:", "Pss_Shmem:", "SwapPss:")) / 1024, 1)

        def rest(what: str) -> None:
            H.wait_for(lambda: json.loads(call("cyclestest", "consumers")) == calm, f"{what}: consumidores de {SERVICES}", timeout=8)
            H.wait_for(lambda: not set(helpers()) - set(idle), f"{what}: ayudantes que sobran {helpers()} frente a {idle}", timeout=12)

        def steady() -> float:
            call("cyclestest", "collect")
            time.sleep(1.5)
            return own()

        try:
            session.start(outputs=2)
            # Past WarmUp, whose compiled surfaces are memory kept on purpose.
            time.sleep(7)
            calm, idle = json.loads(call("cyclestest", "consumers")), helpers()
            readings = {"reposo": steady()}
            during: set[str] = set()
            peak = calm
            for turn in range(1, CYCLES + 1):
                call("hardware", "open")
                if turn % 10 == 1:
                    time.sleep(0.6)
                    during |= set(helpers())
                    peak = [max(a, b) for a, b in zip(peak, json.loads(call("cyclestest", "consumers")))]
                call("hardware", "close")
                call("drawers", "toggle", "settings")
                call("drawers", "toggle", "settings")
                if turn % 20 == 0:
                    rest(f"vuelta {turn}")
                    readings[str(turn)] = steady()
            print(f"consumidores en reposo {calm}, con las vistas {peak}; ayudantes en reposo {idle}, con las vistas {sorted(during)}", flush=True)
            assert during - set(idle) or peak != calm, "nothing was sampled: the cycle proves nothing"
            half, end = readings[str(CYCLES // 2 // 20 * 20)], readings[str(CYCLES)]
            print("MiB propios", readings, flush=True)
            # ponytail: 12 MiB over half the cycles is a leak of 0,25 MiB per opening; below that it is the allocator.
            assert end - half < 12, f"memory keeps growing: {readings}"

            second = session.headless()[0]
            session.focus_monitor(second)
            call("hardware", "open")
            H.wait_for(lambda: set(helpers()) - set(idle) or json.loads(call("cyclestest", "consumers")) != calm, "Hardware mide en la segunda pantalla")
            session.hyprctl("output", "remove", second)
            H.wait_for(lambda: len(session.monitors()) == 1, "una pantalla")
            time.sleep(1)
            if call("hardware", "isOpen") == "true":
                call("hardware", "close")
            rest("sin la pantalla")
            print("ok  la pantalla se fue con Hardware abierto y no quedó nada midiendo", flush=True)
            # Pictures: 4K ones, broken ones and ones it may not read. None
            # is kept at its full size and nothing piles up. Three walks: on a
            # workspace nobody sees Hyprland stops drawing and the fourth would
            # wait for a frame for ever (7.1 too). Twenty are walked in a realm,
            # `bench-realm-shells.py pictures`.
            walks, kept = [], []
            for walk in range(3):
                call("wallpapermanager", "open")
                time.sleep(2 if walk == 0 else 0.6)
                for key in [H.KEY_TAB] * 3 + [H.KEY_DOWN] * 12 + [KEY_UP] * 12:
                    session.tap(key)
                    time.sleep(0.03)
                count, kib = json.loads(call("cyclestest", "decoded"))
                assert count, "no picture was decoded: the walk proves nothing"
                kept.append(kib)
                # A 4K picture decoded whole is 31,6 MiB.
                assert kib / count < 8 * 1024, f"{count} pictures in {kib} KiB"
                call("wallpapermanager", "close")
                walks.append(steady())
            print(f"imágenes: MiB propios tras cada recorrido {walks}, máximo decodificado {max(kept)} KiB", flush=True)
            assert walks[-1] - walks[0] < 12, f"pictures are kept: {walks}"
            readings |= {"imagenes": walks, "decodificado_kib": max(kept)}
            if os.environ.get("CORTETSU_CYCLES_JSON"):
                Path(os.environ["CORTETSU_CYCLES_JSON"]).write_text(json.dumps({"cycles": CYCLES, "own_mib": readings, "peak": peak, "calm": calm}, indent=1))
        finally:
            session.stop()
    print(f"PASS: {CYCLES} aperturas de Hardware y Ajustes sin consumidores, procesos ni memoria de más")
    return 0


if __name__ == "__main__":
    sys.exit(main())
