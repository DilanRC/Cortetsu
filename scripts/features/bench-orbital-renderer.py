#!/usr/bin/env python3
"""Cost of a running Orbital renderer (linux-wallpaperengine): CPU, RSS, GPU memory.

Samples one or more renderer processes for N seconds and prints JSON. No root:
everything comes from /proc/<pid>/{stat,status,fdinfo}.

- CPU %: utime+stime from /proc/<pid>/stat (100 % = one core).
- RSS: VmRSS from /proc/<pid>/status (not /proc/stat, which drifts).
- amdgpu: drm-memory-vram / drm-memory-gtt (drm-resident-* on kernels that
  only publish those) and drm-engine-gfx from the fdinfo of the process. Each
  DRM client is counted once per device even when it holds several fds.
- NVIDIA: nvidia-smi --query-compute-apps. If NVML is broken (driver/library
  mismatch until a reboot) it is reported as unavailable, never as zero.

    bench-orbital-renderer.py [--pid PID ...] [--seconds N] [--interval S]

Without --pid it measures every linux-wallpaperengine of this user. It only
reads: it never signals or starts anything.
"""
from __future__ import annotations

import argparse
import json
import os
import statistics
import subprocess
import sys
import time
from pathlib import Path

TICKS = os.sysconf("SC_CLK_TCK")
KIB = 1024
ENGINE = "linux-wallpaperengine"


def find_renderers() -> list[int]:
    found = []
    for entry in Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        try:
            if entry.stat().st_uid != os.getuid():
                continue
            argv = (entry / "cmdline").read_bytes().split(b"\0")
        except OSError:
            continue
        if argv and Path(argv[0].decode(errors="replace")).name == ENGINE:
            found.append(int(entry.name))
    return sorted(found)


def monitor_of(pid: int) -> str | None:
    try:
        argv = Path(f"/proc/{pid}/cmdline").read_bytes().decode(errors="replace").split("\0")
    except OSError:
        return None
    return argv[argv.index("--screen-root") + 1] if "--screen-root" in argv[:-1] else None


def cpu_ticks(pid: int) -> int:
    # comm may hold spaces and parentheses: fields restart after the last ')'.
    fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    return int(fields[11]) + int(fields[12])


def rss_kib(pid: int) -> int:
    for line in Path(f"/proc/{pid}/status").read_text().splitlines():
        if line.startswith("VmRSS:"):
            return int(line.split()[1])
    return 0


def kib(value: str) -> int:
    number, _, unit = value.strip().partition(" ")
    return int(number) * {"": 1, "KiB": 1, "MiB": KIB, "GiB": KIB * KIB}.get(unit, 1)


def drm_clients(pid: int) -> dict[tuple[str, str], dict[str, int]]:
    """amdgpu clients of the process, one entry per (device, client id)."""
    clients: dict[tuple[str, str], dict[str, int]] = {}
    try:
        names = os.listdir(f"/proc/{pid}/fdinfo")
    except OSError:
        return clients
    for name in names:
        try:
            text = Path(f"/proc/{pid}/fdinfo/{name}").read_text()
        except OSError:
            continue
        info = dict(line.split(":", 1) for line in text.splitlines() if ":" in line)
        info = {k: v.strip() for k, v in info.items()}
        if info.get("drm-driver") != "amdgpu" or "drm-client-id" not in info:
            continue
        key = (info.get("drm-pdev", "?"), info["drm-client-id"])
        clients[key] = {
            "vram_kib": kib(info.get("drm-memory-vram", info.get("drm-resident-vram", "0"))),
            "gtt_kib": kib(info.get("drm-memory-gtt", info.get("drm-resident-gtt", "0"))),
            "gfx_ns": int(info.get("drm-engine-gfx", "0 ns").split()[0]),
        }
    return clients


def per_device(clients: dict[tuple[str, str], dict[str, int]]) -> dict[str, dict[str, int]]:
    devices: dict[str, dict[str, int]] = {}
    for (pdev, _), value in clients.items():
        total = devices.setdefault(pdev, {"vram_kib": 0, "gtt_kib": 0, "gfx_ns": 0})
        for field, number in value.items():
            total[field] += number
    return devices


def nvidia(pids: list[int]) -> dict:
    try:
        run = subprocess.run(
            ["nvidia-smi", "--query-compute-apps=pid,used_memory", "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=10)
    except FileNotFoundError:
        return {"available": False, "reason": "nvidia-smi is not installed"}
    except subprocess.TimeoutExpired:
        return {"available": False, "reason": "nvidia-smi timed out"}
    if run.returncode != 0:
        lines = (run.stdout + run.stderr).strip().splitlines()
        return {"available": False, "reason": lines[0] if lines else f"nvidia-smi exited {run.returncode}"}
    used = {}
    for line in run.stdout.splitlines():
        pid, _, memory = (part.strip() for part in line.partition(","))
        if pid.isdigit() and int(pid) in pids and memory.isdigit():
            used[int(pid)] = int(memory)
    return {"available": True, "used_mib_by_pid": used}


def summary(values: list[float]) -> dict[str, float]:
    return {"mean": round(statistics.fmean(values), 2), "max": round(max(values), 2)} if values else {}


def sample(pids: list[int], seconds: float, interval: float) -> dict:
    state = {pid: {"cpu": [], "rss": [], "dev": {}, "last": None} for pid in pids}
    for pid in pids:
        state[pid]["last"] = (time.monotonic(), cpu_ticks(pid), per_device(drm_clients(pid)))
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        time.sleep(max(0.0, min(interval, end - time.monotonic())))
        for pid, s in state.items():
            if s.get("gone"):
                continue
            try:
                now, ticks, devices = time.monotonic(), cpu_ticks(pid), per_device(drm_clients(pid))
                s["rss"].append(rss_kib(pid) / KIB)
            except (OSError, IndexError):
                s["gone"] = True  # the renderer exited while sampling
                continue
            then, before, previous = s["last"]
            wall = now - then
            s["cpu"].append(100.0 * (ticks - before) / TICKS / wall)
            for pdev, value in devices.items():
                acc = s["dev"].setdefault(pdev, {"vram": [], "gtt": [], "gfx": []})
                acc["vram"].append(value["vram_kib"] / KIB)
                acc["gtt"].append(value["gtt_kib"] / KIB)
                before_ns = previous.get(pdev, value)["gfx_ns"]
                acc["gfx"].append(100.0 * (value["gfx_ns"] - before_ns) / 1e9 / wall)
            s["last"] = (now, ticks, devices)
    processes = []
    for pid, s in state.items():
        processes.append({
            "pid": pid, "monitor": monitor_of(pid), "samples": len(s["cpu"]), "exited": bool(s.get("gone")),
            "cpu_percent": summary(s["cpu"]), "rss_mib": summary(s["rss"]),
            "amdgpu": {pdev: {"vram_mib": summary(a["vram"]), "gtt_mib": summary(a["gtt"]),
                              "gfx_busy_percent": summary(a["gfx"])} for pdev, a in s["dev"].items()},
        })
    return {"seconds": seconds, "interval": interval, "processes": processes, "nvidia": nvidia(pids)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--pid", type=int, action="append", help="renderer PID (repeatable)")
    parser.add_argument("--seconds", type=float, default=10)
    parser.add_argument("--interval", type=float, default=1)
    args = parser.parse_args()
    if args.seconds <= 0 or args.interval <= 0:
        parser.error("--seconds and --interval must be positive")
    pids = args.pid or find_renderers()
    if not pids:
        print(json.dumps({"error": f"no {ENGINE} process found", "nvidia": nvidia([])}), file=sys.stderr)
        return 2
    missing = [pid for pid in pids if not Path(f"/proc/{pid}").is_dir()]
    if missing:
        print(json.dumps({"error": f"PID not found: {missing}"}), file=sys.stderr)
        return 2
    print(json.dumps(sample(pids, args.seconds, args.interval), indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
