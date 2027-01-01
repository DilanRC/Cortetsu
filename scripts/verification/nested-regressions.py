#!/usr/bin/env python3
"""Runtime checks that need a nested Hyprland, run on a free workspace.

    python3 scripts/verification/nested-regressions.py [--workspace N] [LOGDIR]

Each check starts its own Hyprland with an isolated HOME, config and runtime
directory; none touches the desktop's compositor, preferences or
generations, and none submits a password (the lock check uses
pam_permit/pam_deny stacks). The nested windows are born on one workspace
through scripts/integration/ws2_run.py, so focus and the active workspace
never move.

Without --workspace the first empty workspace of eDP-1 is used, never 2 (where
Dilan works) and never the active one. With none free it stops before
starting anything.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CHECKS = (
    "test-cortetsu-lock-runtime.py",
    "test-cortetsu-idle-runtime.py",
    "test-gamemode-runtime.py",
    "test-keybind-editor-runtime.py",
    "test-cortetsu-switcher-runtime.py",
    # The same keyboard flow with Alt+Tab «Clásico» (SwitcherIcons.qml).
    "test-cortetsu-switcher-runtime.py --variant icons",
    # A window that closes while Hyprland has dropped the shell (7.2 F06).
    "test-compositor-cut-nested.py",
    "test-orbital-nested-playback.py",
    # SUPER+W's wide library: header, filters, keyboard and Descubrir on a double helper.
    "test-orbital-library-nested.py",
    # The cover is lifted over a picture; no video and no picture are not «active».
    "test-orbital-first-frame-nested.py",
    # The file chooser's layer window with a filter (it froze the shell, 2026-12-11).
    "test-cortetsu-file-chooser-window-runtime.py",
    "test-cortetsu-hub-fullscreen-nested.py",
    # The launcher's window: ready while closed, gone from an output with a fullscreen window.
    "test-launcher-window-nested.py",
    # Two outputs at different scales (CORTETSU_TEST_SCALES): Hub, OSD, launcher and Overview fit each logical size.
    "test-mixed-scale-nested.py",
    # Monitor rules in one eval: no overlapping layout in between (display.rs eval_batches).
    "test-display-monitor-batch-nested.py",
    # Lid closed with an external output: the internal panel goes off, focus and workspace follow, and it returns (display.rs lid).
    "test-display-lid-nested.py",
    # Duplicar <origen> en <destino>: plan, vista previa, temporizador, revert, tapa y hotplug (display.rs `mirror`).
    "test-display-mirror-nested.py",
    # The displayManager alias opens Settings on every request, not one in three.
    "test-display-shortcut-nested.py",
    # A click outside the session menu closes it; one on its panel does not.
    "test-session-dismiss-nested.py",
    # Caps Lock and Num Lock reach the shell as an event and still reach the window.
    "test-lock-keys-nested.py",
    # SUPER and typing, SUPER+D/V/./J, Print, Alt+Tab at any speed, a clipboard that outlives its application, Enter pastes, images go with their entry.
    "test-daily-keys-nested.py",
    # SUPER+R and CTRL+SUPER+D open the installed Obsidian and WhatsApp, without network or accounts (SKIP if missing).
    "test-app-keys-nested.py",
    # A long command in a tab that is behind: its notice returns to the output, the window and the tab.
    "test-long-jobs-nested.py",
    "test-waiting-agents-nested.py",
    # Hardware, the Center, Orbital, keyboards and the sheet are windows nobody closes; Claude pinned.
    "test-surface-windows-nested.py",
    # The text and the QR of an area, at scale 1 and 1.5: read exactly, and copied only when asked.
    "test-screen-text-nested.py",
    # Five surfaces turned back at 25, 50 and 75 %, reduced motion, a lost screen.
    "test-motion-interrupted-nested.py",
    # One recording on two screens at 1.25: one end and one notice, whoever ends it.
    "test-recording-hub-nested.py",
    # A private application is black through the real portal, and the rest is not.
    "test-private-windows-nested.py",
    # A project opens its windows together, once, on two outputs; a tmux session goes to the terminal that has it.
    "test-project-space-nested.py",
    # The last seconds of a game are kept only while it is in sight.
    "test-game-replay-nested.py",
    # A scene on trial while a monitor leaves and returns; ten toggles in a row leave no surface open.
    "test-scenes-nested.py",
    # A hundred openings: no consumer, helper or memory left.
    "test-surface-cycles-nested.py",
    # The desktop editor and the scenes page with keys alone, at 1.25 and 2.
    "test-desktop-keyboard-nested.py",
    # What is opened while WarmUp still compiles.
    "test-early-open-nested.py",
    # Locked: no request, no title of a private player, nothing a notification says.
    "test-lock-private-nested.py",
    # What a narrow Hub folds into «Más», and a list of wallpapers for one screen.
    "test-screen-differences-nested.py",
    # «Más» on every shape of screen (7.2 F07).
    "test-hub-fold-nested.py --scales 1,1.5",
    "test-hub-fold-nested.py --scales 1.25,2",
    "bench-osd-lock-latency.py",
)


def hypr(*args: str):
    return json.loads(subprocess.run(["hyprctl", *args, "-j"], text=True, capture_output=True, check=True).stdout)


def free_workspace() -> int | None:
    active = hypr("activeworkspace")["id"]
    for workspace in sorted(hypr("workspaces"), key=lambda w: w["id"]):
        if (workspace["monitor"] == "eDP-1" and workspace["windows"] == 0
                and workspace["id"] not in (2, active) and workspace["id"] > 0):
            return workspace["id"]
    return None


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--workspace", type=int)
    parser.add_argument("logdir", nargs="?")
    options = parser.parse_args()
    workspace = options.workspace or free_workspace()
    if workspace is None or workspace == 2:
        print("ERROR: no free eDP-1 workspace (other than 2 and the active one)", file=sys.stderr)
        return 2
    logs = Path(options.logdir or tempfile.mkdtemp(prefix="cortetsu-nested-"))
    logs.mkdir(parents=True, exist_ok=True)
    failed = []
    for check in CHECKS:
        script, *arguments = check.split()
        log = logs / f"{check.replace(' ', '_')}.log"
        code = subprocess.run([sys.executable, str(ROOT / "scripts/integration/ws2_run.py"), "--workspace", str(workspace),
                               "--timeout", "900", str(log), "--", sys.executable, str(ROOT / "scripts/features" / script),
                               *arguments]).returncode
        last = (log.read_text(errors="replace").strip().splitlines() or [""])[-1]
        print(f"{'PASS' if code == 0 else 'FAIL'} {check}: {last[:200]}")
        if code != 0:
            failed.append(check)
    print(f"logs: {logs}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
