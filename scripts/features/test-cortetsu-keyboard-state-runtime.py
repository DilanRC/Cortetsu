#!/usr/bin/env python3
"""Runtime check of keyboard lock and layout state in the real CortetsuHypr adapter.

`hyprctl` is a stand-in on PATH that replays a fixture, so the check does not
depend on the live keyboard and never changes compositor state.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "services"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    // Singletons load on first use; the shell references this one at startup.
    readonly property var adapter: CortetsuHypr
    function verify(value, reason) { if (!value) { console.log("KEYBOARD_FAIL", reason); return; } checks++; }

    Process {
        id: enableChangedDevice
        command: ["touch", Quickshell.env("CORTETSU_TEST_TRIGGER_FILE")]
    }

    Timer {
        interval: 500; repeat: true; running: true
        onTriggered: {
            if (!CortetsuConfig.loaded)
                return;
            root.step++;
            if (root.step === 1) {
                root.verify(CortetsuHypr.keyboardKnown, "the startup read is accepted");
                root.verify(CortetsuHypr.capsLock && !CortetsuHypr.numLock, "lock keys come from the main keyboard");
                root.verify(CortetsuHypr.kbLayout === "us" && CortetsuHypr.kbLayoutFull === "English (US)",
                            "the active layout follows active_layout_index");
                CortetsuConfig.load(JSON.stringify({ bar: { persistent: true,
                    scrollActions: { brightness: false, workspaces: false },
                    tray: { compact: true }, activeWindow: { compact: false },
                    clock: { showDate: true } } }));
                root.verify(!("persistent" in CortetsuConfig.bar)
                    && !("workspaces" in CortetsuConfig.bar.scrollActions)
                    && !("brightness" in CortetsuConfig.bar.scrollActions)
                    && !("compact" in CortetsuConfig.bar.tray)
                    && !("compact" in CortetsuConfig.bar.activeWindow)
                    && !("showDate" in CortetsuConfig.bar.clock),
                    "old retired bar preferences load and remain unexposed");
                // 4.0 F2: a newer format is read but never rewritten as schema 1.
                CortetsuConfig.load(JSON.stringify({ schema: 2, terminalCommand: ["foot"] }));
                CortetsuConfig.save();
                root.verify(CortetsuConfig.futureSchema && CortetsuConfig.saveState === "failed"
                    && CortetsuConfig.terminalCommand[0] === "foot", "a future-schema file is read and never saved");
                CortetsuConfig.load(JSON.stringify({ schema: 1 }));
                root.verify(!CortetsuConfig.futureSchema, "schema 1 is writable again");
                CortetsuHypr.acceptKeyboardState("not json");
                root.verify(!CortetsuHypr.keyboardKnown, "an unreadable answer is reported as unknown");
                CortetsuHypr.acceptKeyboardState(JSON.stringify({ keyboards: [] }));
                root.verify(!CortetsuHypr.keyboardKnown, "no keyboard is reported as unknown");
                CortetsuConfig.toastCapsLockChanged = true;
                CortetsuConfig.toastNumLockChanged = true;
                CortetsuConfig.toastKbLayoutChanged = true;
                CortetsuHypr.acceptKeyboardState(JSON.stringify(@DEVICES@));
                CortetsuHypr.acceptKeyboardState(JSON.stringify(@DEVICES@));
                CortetsuHypr.acceptKeyboardState(JSON.stringify(@CHANGED_DEVICES@));
                root.verify(CortetsuToaster.toasts.length === 3, "lock and layout changes create three toasts " + JSON.stringify(CortetsuToaster.toasts.map(t => t.title + ":" + t.message)));
                enableChangedDevice.running = true;
                // Three keys in a row are one question, asked after the last.
                CortetsuHypr.lockKeyUsed();
                CortetsuHypr.lockKeyUsed();
                CortetsuHypr.lockKeyUsed();
            } else if (root.step === 4) {
                root.verify(CortetsuHypr.keyboardKnown && !CortetsuHypr.capsLock
                    && CortetsuHypr.numLock && CortetsuHypr.kbLayoutFull === "Spanish",
                    "a lock key re-reads lock and layout state");
                root.verify(CortetsuToaster.toasts.length === 3, "lock and layout changes create three toasts " + JSON.stringify(CortetsuToaster.toasts.map(t => t.title + ":" + t.message)));
                console.log("KEYBOARD_RUNTIME_PASS", root.checks);
                Qt.quit();
            }
        }
    }
}
"""

DEVICES = {"keyboards": [
    {"name": "virtual", "layout": "es", "active_layout_index": 0, "active_keymap": "Spanish",
     "capsLock": False, "numLock": True, "main": False},
    {"name": "main", "layout": "latam,us", "active_layout_index": 1, "active_keymap": "English (US)",
     "capsLock": True, "numLock": False, "main": True},
]}
CHANGED_DEVICES = {"keyboards": [
    {"name": "main", "layout": "es,us", "active_layout_index": 0, "active_keymap": "Spanish",
     "capsLock": False, "numLock": True, "main": True},
]}

with tempfile.TemporaryDirectory(prefix="cortetsu-keyboard-state-") as temporary:
    folder = Path(temporary)
    (folder / "modules").mkdir()
    (folder / "bin").mkdir()
    (folder / "config/cortetsu").mkdir(parents=True)
    (folder / "config/cortetsu/preferences.json").write_text(json.dumps({
        "toastCapsLockChanged": False,
        "toastNumLockChanged": False,
        "toastKbLayoutChanged": False,
    }))
    shutil.copy(ROOT / "modules/CortetsuHypr.qml", folder / "modules/CortetsuHypr.qml")
    shutil.copy(ROOT / "modules/CortetsuShortcut.qml", folder / "modules/CortetsuShortcut.qml")
    for helper in ("CortetsuToplevels.js", "CortetsuFullscreen.js", "CortetsuHyprActions.js",
                   "CortetsuHyprEventPolicy.js", "CortetsuHyprEventStream.qml"):
        shutil.copy(ROOT / "modules" / helper, folder / "modules" / helper)
    shutil.copy(ROOT / "modules/CortetsuConfig.qml", folder / "modules/CortetsuConfig.qml")
    shutil.copy(ROOT / "modules/ThemePreferences.js", folder / "modules/ThemePreferences.js")
    shutil.copy(ROOT / "modules/HubAnchor.js", folder / "modules/HubAnchor.js")
    shutil.copy(ROOT / "modules/WindowStyle.js", folder / "modules/WindowStyle.js")
    shutil.copy(ROOT / "modules/WindowPrivacy.js", folder / "modules/WindowPrivacy.js")
    shutil.copy(ROOT / "modules/Gestures.js", folder / "modules/Gestures.js")
    shutil.copy(ROOT / "modules/OverviewStyle.js", folder / "modules/OverviewStyle.js")
    shutil.copy(ROOT / "modules/ScreenPrefs.js", folder / "modules/ScreenPrefs.js")
    shutil.copy(ROOT / "modules/HubLayout.js", folder / "modules/HubLayout.js")
    shutil.copy(ROOT / "modules/KeptCopy.qml", folder / "modules/KeptCopy.qml")
    shutil.copy(ROOT / "modules/CarryOver.js", folder / "modules/CarryOver.js")
    shutil.copy(ROOT / "modules/SurfaceRegistry.js", folder / "modules/SurfaceRegistry.js")
    shutil.copy(ROOT / "modules/CortetsuTypography.js", folder / "modules/CortetsuTypography.js")
    (folder / "modules/desktop").mkdir(parents=True, exist_ok=True)
    shutil.copy(ROOT / "modules/desktop/DesktopLayout.js", folder / "modules/desktop/DesktopLayout.js")
    (folder / "theme").mkdir()
    shutil.copy(ROOT / "theme/ThemeProfiles.js", folder / "theme/ThemeProfiles.js")
    (folder / "services").mkdir()
    shutil.copy(ROOT / "services/SpectrumForms.js", folder / "services/SpectrumForms.js")
    shutil.copy(ROOT / "services/CortetsuToaster.qml", folder / "services/CortetsuToaster.qml")
    fake = folder / "bin/hyprctl"
    fake.write_text("""#!/bin/sh
echo "$*" >> "$CORTETSU_TEST_TRIGGER_FILE.calls"
if [ ! -f "$CORTETSU_TEST_TRIGGER_FILE" ]; then
    cat <<'JSON'
""" + json.dumps(DEVICES) + """
JSON
else
    cat <<'JSON'
""" + json.dumps(CHANGED_DEVICES) + """
JSON
fi
""")
    fake.chmod(0o700)
    # Notifications from CortetsuConfig stay inside the test.
    (folder / "bin/notify-send").write_text("#!/bin/sh\nexit 0\n")
    (folder / "bin/notify-send").chmod(0o700)
    shell = SHELL.replace("@DEVICES@", json.dumps(DEVICES)).replace("@CHANGED_DEVICES@", json.dumps(CHANGED_DEVICES))
    (folder / "shell.qml").write_text(shell)
    isolated = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
    result = subprocess.run(
        ["quickshell", "-p", str(folder / "shell.qml")],
        env={**isolated, "QT_QPA_PLATFORM": "offscreen", "PATH": f"{folder / 'bin'}:{os.environ['PATH']}",
             "XDG_CONFIG_HOME": str(folder / "config"), "CORTETSU_TEST_TRIGGER_FILE": str(folder / "changed-device")},
        capture_output=True, text=True, timeout=20,
    )
    output = result.stdout + result.stderr
    assert result.returncode == 0, output
    assert "KEYBOARD_FAIL" not in output, output
    assert "KEYBOARD_RUNTIME_PASS 11" in output, output
    for marker in ("TypeError", "ReferenceError"):
        assert marker not in output, output

    assert (folder / "changed-device.calls").read_text().count("devices") == 2, "startup and one burst of lock keys"

    # With lock-key toasts on and nobody typing, hyprctl runs once, at startup:
    # lock keys and layouts come as events and nothing polls.
    # Outside the shell folder: Quickshell reloads when files inside it change.
    outside = Path(tempfile.mkdtemp(prefix="cortetsu-keyboard-calls-"))
    (outside / "config/cortetsu").mkdir(parents=True)
    (outside / "config/cortetsu/preferences.json").write_text(json.dumps({
        "toastCapsLockChanged": True, "toastNumLockChanged": True, "toastKbLayoutChanged": True}))
    calls = outside / "idle.calls"
    (folder / "idle.qml").write_text('import QtQuick\nimport Quickshell\nimport "modules"\n'
        'ShellRoot { readonly property var a: CortetsuHypr\n'
        '  Timer { interval: 3500; running: true; onTriggered: Qt.quit() } }\n')
    # Detached from any running compositor, so no live Hyprland event refreshes it.
    idle = subprocess.run(["quickshell", "-p", str(folder / "idle.qml")],
        env={**isolated, "QT_QPA_PLATFORM": "offscreen", "PATH": f"{folder / 'bin'}:{os.environ['PATH']}",
             "XDG_CONFIG_HOME": str(outside / "config"), "CORTETSU_TEST_TRIGGER_FILE": str(outside / "idle")},
        capture_output=True, text=True, timeout=20)
    assert idle.returncode == 0 and "Configuration Loaded" in idle.stdout + idle.stderr, idle.stdout + idle.stderr
    assert "TypeError" not in idle.stderr and "ReferenceError" not in idle.stderr, idle.stderr
    assert calls.read_text().count("devices") == 1, calls.read_text() + idle.stdout + idle.stderr
    shutil.rmtree(outside)

print("PASS: keyboard lock and layout state come from the compositor, and unknown stays unknown")
