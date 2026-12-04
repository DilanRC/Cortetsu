"""CortetsuSpectrum restarts cava after being switched off and on.

FileView emits no saved for text identical to what it already holds, so the
second start writes nothing; the service must still mark the configuration
ready or cava never runs again until the shell restarts.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

repo = Path(__file__).resolve().parents[2]

with tempfile.TemporaryDirectory(prefix="cortetsu-spectrum-") as tmp:
    root = Path(tmp)
    (root / "services").mkdir()
    (root / "modules").mkdir()
    (root / "bin").mkdir()
    (root / "run").mkdir(mode=0o700)
    shutil.copy(repo / "cortetsu/services/CortetsuSpectrum.qml", root / "services")
    (root / "modules/qmldir").write_text("singleton CortetsuConfig 1.0 CortetsuConfig.qml\n")
    (root / "modules/CortetsuConfig.qml").write_text(
        "pragma Singleton\nimport Quickshell\n"
        "Singleton { property int visualiserBars: 4; property bool visualiserEnabled: true }\n")
    (root / "services/qmldir").write_text("singleton CortetsuSpectrum 1.0 CortetsuSpectrum.qml\n")
    cava = root / "bin/cava"
    cava.write_text("#!/bin/sh\necho \"started $*\" >> \"$SPECTRUM_LOG\"\n"
                    "while :; do echo '50;50;50;50'; sleep 0.1; done\n")
    cava.chmod(0o755)
    log = root / "cava.log"
    (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "modules"
import "services"
ShellRoot {
    id: root
    property int step: 0
    property int waited: 0
    function fail(msg) { console.log("SPECTRUM_FAIL " + msg); Qt.exit(1); }
    readonly property var steps: [
        () => CortetsuSpectrum.available,
        () => { CortetsuConfig.visualiserEnabled = false; return true; },
        () => !CortetsuSpectrum.available && !CortetsuSpectrum.configReady,
        () => { CortetsuConfig.visualiserEnabled = true; return true; },
        () => CortetsuSpectrum.configReady && CortetsuSpectrum.available
    ]
    Timer {
        running: true; repeat: true; interval: 50
        onTriggered: {
            if (root.steps[root.step]()) { root.step++; root.waited = 0; }
            else if (++root.waited > 100) root.fail("timeout at step " + root.step);
            if (root.step === root.steps.length) { console.log("SPECTRUM_PASS"); Qt.exit(0); }
        }
    }
}
''')
    env = dict(os.environ, PATH=f"{root / 'bin'}:{os.environ['PATH']}", XDG_RUNTIME_DIR=str(root / "run"),
               SPECTRUM_LOG=str(log), QS_DISABLE_CRASH_HANDLER="1", QT_QPA_PLATFORM="offscreen")
    out = subprocess.run(["qs", "-p", str(root / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
    text = out.stdout + out.stderr
    assert "SPECTRUM_PASS" in text, text[-2000:]
    assert log.read_text().count("started") == 2, log.read_text()

print("PASS: the spectrum restarts cava after being switched off and on")
