#!/usr/bin/env python3
"""What is running and what is about to be measured (plan 7.0, P00.01).

Reads only. Prints JSON; what could not be read is null, never a guess. Two
runs without changes print the same `id`. Do not compare measurements whose
`id` differs: the difference may come from Qt, the driver or the screen.

    release-inventory.py [--worktree DIR]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import re
import subprocess
from pathlib import Path


def run(*command: str) -> str | None:
    try:
        done = subprocess.run(command, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return done.stdout.strip() or None if done.returncode == 0 else None


def package(name: str, field: str) -> str | None:
    match = re.search(rf"^{field}\s*:\s*(.+)$", run("env", "LC_ALL=C", "pacman", "-Qi", name) or "", re.M)
    return match[1].strip() if match else None


def generation(link: Path) -> dict | None:
    try:
        path = link.resolve(strict=True)
        build = json.loads((path / "BUILD.json").read_text())
    except (OSError, ValueError):
        return None
    return {"id": path.name, "commit": build.get("repositoryRevision")}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--worktree", type=Path, default=Path(__file__).resolve().parents[2])
    tree = parser.parse_args().worktree
    runtime = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "quickshell/cortetsu"
    git = lambda *args: run("git", "-C", str(tree), *args)
    head = git("rev-parse", "HEAD")
    current = generation(runtime / "current")
    monitors = json.loads(run("hyprctl", "monitors", "-j") or "null")
    hyprland = json.loads(run("hyprctl", "version", "-j") or "null")
    data = {
        "worktree": {"commit": head, "dirty": bool(git("status", "--porcelain", "--", "cortetsu", "config", "dotfiles", "scripts"))},
        "installed": current,
        "reserve": generation(runtime / "previous"),
        "installed_matches_worktree": None if not current or not head or not current["commit"] else head == current["commit"],
        # «6.12.1 (built against 6.12.1)»: two versions here explain crashes.
        "qt": next((line[4:] for line in (run("qs", "--version", "-v") or "").splitlines() if line.startswith("Qt: ")), None),
        "quickshell": {"version": package("quickshell-git", "Version"), "built": package("quickshell-git", "Build Date")},
        "hyprland": hyprland and hyprland.get("version"),
        "kernel": platform.release(),
        "power": run("powerprofilesctl", "get"),
        "on_battery": {"true": True, "false": False}.get((run("busctl", "--json=short", "get-property", "org.freedesktop.UPower", "/org/freedesktop/UPower", "org.freedesktop.UPower", "OnBattery") or "").partition('"data":')[2].strip("}")),
        "outputs": monitors and [{key: item.get(key) for key in ("name", "width", "height", "refreshRate", "scale")} for item in monitors],
    }
    data["id"] = hashlib.sha256(json.dumps(data, sort_keys=True).encode()).hexdigest()[:16]
    print(json.dumps(data, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
