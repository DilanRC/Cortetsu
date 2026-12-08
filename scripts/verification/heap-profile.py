#!/usr/bin/env python3
"""Heap profile of an isolated Cortetsu shell under heaptrack.

    python3 scripts/integration/ws2_run.py --workspace N LOG -- \
        python3 scripts/verification/heap-profile.py [--idle SECONDS] OUTDIR

The shell is the one composed from this checkout, started by the launcher
harness in a nested Hyprland with its own HOME, D-Bus and runtime directory.
Only `qs` runs under heaptrack: the session's shell is never attached or
signalled. After the idle period the shell is stopped with SIGTERM so
heaptrack writes its data, and heaptrack_print's summary and top peak
allocators are saved next to the raw file.
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
from launcher_harness import Session, wait_for  # noqa: E402


class HeapSession(Session):
    def __init__(self, base: Path, out: Path):
        super().__init__(base)
        self.out = out

    def start_shell(self, log_mode: str = "a") -> None:
        self.shell = subprocess.Popen(
            ["heaptrack", "--record-only", "-o", str(self.out / "qs"), "qs", "-p", str(self.shell_dir)],
            env=self.env(), start_new_session=True,
            stdout=(self.logs / "qs.log").open(log_mode), stderr=subprocess.STDOUT)
        # heaptrack slows startup several times over.
        wait_for(lambda: self.ipc("drawers", "list").returncode == 0, "IPC de Cortetsu", timeout=240)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--idle", type=int, default=120)
    parser.add_argument("outdir")
    options = parser.parse_args()
    out = Path(options.outdir).resolve()
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="cortetsu-heap-") as tmp:
        session = HeapSession(Path(tmp), out)
        try:
            session.start()
            print(f"shell listo; reposo {options.idle} s", flush=True)
            time.sleep(options.idle)
            # SIGTERM to qs only (heaptrack's child), so heaptrack sees a
            # normal exit and finishes its file.
            qs = subprocess.run(["pgrep", "-g", str(session.shell.pid), "-x", "qs"],
                                capture_output=True, text=True).stdout.split()
            for pid in qs:
                os.kill(int(pid), signal.SIGTERM)
            session.shell.wait(120)
        finally:
            session.stop()
            for log in session.logs.iterdir():
                (out / log.name).write_bytes(log.read_bytes())
    data = sorted(out.glob("qs*.zst")) or sorted(out.glob("qs*.gz"))
    if not data:
        print("ERROR: heaptrack no escribió datos", file=sys.stderr)
        return 1
    for name, args in (("summary.txt", ["--print-peaks", "--print-allocators", "--print-leaks"]),):
        report = subprocess.run(["heaptrack_print", *args, "--peak-limit", "25", "-f", str(data[-1])],
                                capture_output=True, text=True)
        (out / name).write_text(report.stdout + report.stderr)
    print(f"datos: {data[-1]}\ninforme: {out / 'summary.txt'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
