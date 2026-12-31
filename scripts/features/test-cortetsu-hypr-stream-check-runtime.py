#!/usr/bin/env python3
"""Runtime check of UMB-02's residual: a lost Hyprland event stream is found
when Overview or the switcher opens, with no polling while the shell is idle.

The real CortetsuHypr adapter (copied with its helpers) runs against a stand-in `hyprctl` on PATH that
answers `activeworkspace` with workspace 7 (the model knows none) and logs
every call. Nothing touches a compositor.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import Quickshell
import "modules"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    readonly property var adapter: CortetsuHypr
    function verify(value, reason) { if (!value) { console.log("STREAM_FAIL", reason); return; } checks++; }

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            root.step++;
            const mode = Quickshell.env("CORTETSU_TEST_MODE");
            if (root.step === 1) {
                root.verify(!CortetsuHypr.eventStreamLost, "starts with a live stream");
                // Two openings in a row: only the first arms the check.
                CortetsuHypr.checkEventStream();
                root.verify(CortetsuHypr.streamCheckSince > 0, "an opening arms the check");
                const armedAt = CortetsuHypr.streamCheckSince;
                CortetsuHypr.checkEventStream();
                root.verify(CortetsuHypr.streamCheckSince === armedAt, "a second opening does not re-arm it");
                root.verify(!CortetsuHypr.eventStreamLost, "nothing is decided at open");
            } else if (root.step === 4 && mode === "event") {
                // A legitimate workspace change inside the window.
                CortetsuHypr.handleEvent("workspace", "7", true);
            } else if (root.step === 24) {
                if (mode === "event")
                    root.verify(!CortetsuHypr.eventStreamLost, "an event inside the window is not a loss");
                else {
                    root.verify(CortetsuHypr.eventStreamLost, "no event and another workspace: stream lost");
                    // The fallback already reads the socket: no further probe.
                    CortetsuHypr.checkEventStream();
                }
            } else if (root.step === 44) {
                console.log("STREAM_RUNTIME_PASS", root.checks);
                Qt.quit();
            }
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-stream-check-") as temporary:
    folder = Path(temporary)
    (folder / "modules").mkdir()
    (folder / "bin").mkdir()
    (folder / "theme").mkdir()
    (folder / "services").mkdir()
    (folder / "modules/desktop").mkdir()
    (folder / "config/cortetsu").mkdir(parents=True)
    # ponytail: a copy, not the real tree. CortetsuHypr imports qs.modules and
    # qs.services, so pointing at the tree loads the whole shell (measured:
    # "module qs.services is not installed"). Revisit if a slim singleton exists.
    for helper in ("CortetsuHypr.qml", "CortetsuShortcut.qml", "CortetsuToplevels.js", "CortetsuFullscreen.js", "CortetsuHyprActions.js",
                   "CortetsuHyprEventPolicy.js", "CortetsuHyprEventStream.qml", "CortetsuConfig.qml",
                   "ThemePreferences.js", "HubAnchor.js", "WindowStyle.js", "WindowPrivacy.js", "Gestures.js", "OverviewStyle.js", "ScreenPrefs.js", "HubLayout.js", "CarryOver.js", "KeptCopy.qml",
                   "SurfaceRegistry.js", "CortetsuTypography.js"):
        shutil.copy(ROOT / "modules" / helper, folder / "modules" / helper)
    shutil.copy(ROOT / "modules/desktop/DesktopLayout.js", folder / "modules/desktop/DesktopLayout.js")
    shutil.copy(ROOT / "theme/ThemeProfiles.js", folder / "theme/ThemeProfiles.js")
    shutil.copy(ROOT / "services/SpectrumForms.js", folder / "services/SpectrumForms.js")
    shutil.copy(ROOT / "services/CortetsuToaster.qml", folder / "services/CortetsuToaster.qml")
    fake = folder / "bin/hyprctl"
    fake.write_text("""#!/bin/sh
echo "$*" >> "$CORTETSU_TEST_CALLS"
case "$*" in
    *activeworkspace*) echo '{"id": 7, "name": "7"}';;
    *) echo '[]';;
esac
""")
    fake.chmod(0o700)
    (folder / "bin/notify-send").write_text("#!/bin/sh\nexit 0\n")
    (folder / "bin/notify-send").chmod(0o700)
    (folder / "shell.qml").write_text(SHELL)
    isolated = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}

    def run(mode):
        # Calls and config live outside the shell folder: Quickshell reloads on changes inside it.
        outside = Path(tempfile.mkdtemp(prefix="cortetsu-stream-calls-"))
        (outside / "config/cortetsu").mkdir(parents=True)
        calls = outside / "calls"
        calls.touch()
        result = subprocess.run(
            ["quickshell", "-p", str(folder / "shell.qml")],
            env={**isolated, "QT_QPA_PLATFORM": "offscreen", "PATH": f"{folder / 'bin'}:{os.environ['PATH']}",
                 "XDG_CONFIG_HOME": str(outside / "config"), "CORTETSU_TEST_CALLS": str(calls),
                 "CORTETSU_TEST_MODE": mode},
            capture_output=True, text=True, timeout=30)
        output = result.stdout + result.stderr
        assert result.returncode == 0, output
        assert "STREAM_FAIL" not in output, output
        assert "STREAM_RUNTIME_PASS 5" in output, output
        for marker in ("TypeError", "ReferenceError"):
            assert marker not in output, output
        count = calls.read_text().count("activeworkspace")
        shutil.rmtree(outside)
        return count

    # Lost stream: exactly one probe for two opens, and none for the third
    # (the fallback is already reading the socket).
    count = run("lost")
    assert count == 1, count
    # Control: an event inside the 1.5 s window means the stream is fine, and
    # no hyprctl runs at all.
    count_event = run("event")
    assert count_event == 0, count_event

# The surfaces that ask for the check.
for name in ("OverviewController.qml", "SwitcherController.qml"):
    assert "CortetsuHypr.checkEventStream()" in (ROOT / "modules" / name).read_text(encoding="utf-8"), name

print("PASS: a lost Hyprland event stream is found when Overview or the switcher opens, never while idle")
