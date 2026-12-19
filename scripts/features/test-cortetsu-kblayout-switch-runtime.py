#!/usr/bin/env python3
"""Runtime check of KbLayoutModel.switchTo against a stand-in hyprctl.

Four switches, each behaving differently: applied (exit 0, index read back
matches), refused with exit 0 (index unchanged), refused with a non-zero
exit, and applied but unreadable (JSON garbage). Only the first stays silent.
Clicks while a switch or its read-back is open must never reach hyprctl.
Nothing touches a compositor.
"""
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

FAKE = """#!/bin/sh
state="$CORTETSU_TEST_STATE"
case "$*" in
    *switchxkblayout*)
        n=$(($(cat "$state/count" 2>/dev/null || echo 0) + 1))
        echo $n > "$state/count"
        echo "$3" >> "$state/requested"
        case $n in
            1) echo "$3" > "$state/index"; echo ok;;
            2) echo ok;;
            3) echo "invalid layout"; exit 1;;
            4) echo "$3" > "$state/index"; touch "$state/garbage"; echo ok;;
        esac;;
    *getoption*) echo '{"str": "us,es,fr,de"}';;
    *devices*)
        if [ -f "$state/garbage" ]; then echo "not json"; exit 0; fi
        echo "{\\"keyboards\\": [{\\"name\\": \\"kb\\", \\"main\\": true, \\"layout\\": \\"us,es,fr,de\\", \\"active_layout_index\\": $(cat "$state/index" 2>/dev/null || echo 0)}]}";;
esac
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-kblayout-") as temporary:
    folder = Path(temporary)
    (folder / "bin").mkdir()
    (folder / "state").mkdir()
    (folder / "config").mkdir()
    fake = folder / "bin/hyprctl"
    fake.write_text(FAKE)
    fake.chmod(0o700)
    isolated = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
    result = subprocess.run(
        ["qs", "-p", str(ROOT / "cortetsu/KbLayoutSwitchFixture.qml"), "--no-color"],
        env={**isolated, "QT_QPA_PLATFORM": "offscreen", "PATH": f"{folder / 'bin'}:{os.environ['PATH']}",
             "CORTETSU_TEST_STATE": str(folder / "state"), "XDG_CONFIG_HOME": str(folder / "config")},
        capture_output=True, text=True, timeout=20)
    output = result.stdout + result.stderr
    assert result.returncode == 0, output
    assert "KBLAYOUT_FAIL" not in output, output
    assert "KBLAYOUT_PASS" in output, output
    # Only the four deliberate switches reached hyprctl; the clicks sent while
    # a switch or its read-back was open were dropped.
    requested = (folder / "state/requested").read_text().split()
    assert requested == ["1", "2", "3", "4"], requested
    for marker in ("TypeError", "ReferenceError", "Binding loop"):
        assert marker not in output, output

print("PASS: a keyboard layout switch Hyprland did not apply is announced; an applied one stays silent")
