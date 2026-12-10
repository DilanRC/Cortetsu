#!/usr/bin/env python3
"""Heap profile of an isolated Cortetsu shell under heaptrack, or (--v4) of
its JavaScript heap from Qt's own GC statistics.

    python3 scripts/integration/ws2_run.py --workspace N LOG -- \
        python3 scripts/verification/heap-profile.py [--idle SECONDS] OUTDIR

The shell is the one composed from this checkout, started by the launcher
harness in a nested Hyprland with its own HOME, D-Bus and runtime directory.
Only `qs` runs under heaptrack: the session's shell is never attached or
signalled. With --v4 qs runs without heaptrack, with QV4_MM_STATS and the
qt.qml.gc logging categories, and smaps_rollup is read before stopping it.
After the idle period the shell is stopped with SIGTERM so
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
    def __init__(self, base: Path, out: Path, v4: bool, extra_env: dict, thp_off: bool = False):
        super().__init__(base)
        self.out = out
        self.v4 = v4
        self.extra_env = extra_env
        self.thp_off = thp_off

    def start_shell(self, log_mode: str = "a") -> None:
        env = self.env() | self.extra_env
        command = ["qs", "-p", str(self.shell_dir)]
        if self.thp_off:
            # prctl(PR_SET_THP_DISABLE) survives execve: qs and only qs runs
            # without transparent huge pages.
            command = [sys.executable, "-c", "import ctypes, os, sys; "
                       "assert ctypes.CDLL(None).prctl(41, 1, 0, 0, 0) == 0; os.execvp(sys.argv[1], sys.argv[1:])",
                       *command]
        if self.v4:
            env |= {"QV4_MM_STATS": "1",
                    "QT_LOGGING_RULES": "qt.qml.gc.statistics=true;qt.qml.gc.allocatorStats=true"}
        else:
            command = ["heaptrack", "--record-only", "-o", str(self.out / "qs"), *command]
        self.shell = subprocess.Popen(
            command, env=env, start_new_session=True,
            stdout=(self.logs / "qs.log").open(log_mode), stderr=subprocess.STDOUT)
        # heaptrack slows startup several times over.
        wait_for(lambda: self.ipc("drawers", "list").returncode == 0, "IPC de Cortetsu", timeout=240)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--idle", type=int, default=120)
    parser.add_argument("--v4", action="store_true")
    parser.add_argument("--thp-off", action="store_true", help="run qs with transparent huge pages disabled")
    parser.add_argument("--env", action="append", default=[], metavar="NAME=VALUE",
                        help="extra environment for qs only, e.g. MALLOC_ARENA_MAX=2")
    parser.add_argument("outdir")
    options = parser.parse_args()
    out = Path(options.outdir).resolve()
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="cortetsu-heap-") as tmp:
        session = HeapSession(Path(tmp), out, options.v4,
                             dict(item.split('=', 1) for item in options.env), options.thp_off)
        try:
            session.start()
            print(f"shell listo; reposo {options.idle} s", flush=True)
            time.sleep(options.idle)
            # SIGTERM to qs only (heaptrack's child), so heaptrack sees a
            # normal exit and finishes its file.
            qs = subprocess.run(["pgrep", "-g", str(session.shell.pid), "-x", "qs"],
                                capture_output=True, text=True).stdout.split()
            for pid in qs:
                rollup = Path(f"/proc/{pid}/smaps_rollup").read_text()
                (out / "smaps_rollup.txt").write_text(rollup)
                (out / "status.txt").write_text(Path(f"/proc/{pid}/status").read_text())
                (out / "smaps.txt").write_text(Path(f"/proc/{pid}/smaps").read_text())
                # Proof that --env reached qs: only the requested names.
                environ = Path(f"/proc/{pid}/environ").read_bytes().split(b"\0")
                names = {key.encode() for key in session.extra_env}
                (out / "env.txt").write_bytes(b"\n".join(e for e in environ if e.split(b"=", 1)[0] in names))
                os.kill(int(pid), signal.SIGTERM)
            session.shell.wait(120)
        finally:
            session.stop()
            for log in session.logs.iterdir():
                (out / log.name).write_bytes(log.read_bytes())
    if options.v4:
        print(f"registro: {out / 'qs.log'}")
        return 0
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
