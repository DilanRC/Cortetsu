"""CortetsuSpectrum restarts cava after being switched off and on.

FileView emits no saved for text identical to what it already holds, so the
second start writes nothing; the service must still mark the configuration
ready or cava never runs again until the shell restarts. A cava that dies on
its own (the audio server restarted) comes back after a rest.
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
        "Singleton { property int visualiserBars: 4 }\n")
    (root / "services/qmldir").write_text("singleton CortetsuSpectrum 1.0 CortetsuSpectrum.qml\n")
    cava = root / "bin/cava"
    cava.write_text("#!/bin/sh\necho \"started $*\" >> \"$SPECTRUM_LOG\"\n"
                    "[ \"$(wc -l < \"$SPECTRUM_LOG\")\" -eq 1 ] && { echo '50;50;50;50'; sleep 0.3; exit 1; }\n"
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
    property int settled: 0
    function fail(msg) { console.log("SPECTRUM_FAIL " + msg); Qt.exit(1); }
    readonly property var steps: [
        () => { if (CortetsuSpectrum.shouldRun) fail("cava runs with nobody looking"); CortetsuSpectrum.consumers = 1; return true; },
        () => CortetsuSpectrum.available,
        // The first cava dies, as when the audio server restarts.
        () => !CortetsuSpectrum.available && CortetsuSpectrum.resting,
        () => CortetsuSpectrum.available,
        () => { CortetsuSpectrum.consumers = 0; return true; },
        () => !CortetsuSpectrum.available && !CortetsuSpectrum.configReady,
        () => { CortetsuSpectrum.consumers = 1; return true; },
        () => CortetsuSpectrum.configReady && CortetsuSpectrum.available,
        // Off and on before cava is gone: its exit was asked for, no rest.
        () => { CortetsuSpectrum.consumers = 0; CortetsuSpectrum.consumers = 1; return true; },
        () => { if (CortetsuSpectrum.resting) fail("an exit asked for counts as a failure"); return ++root.settled > 12; },
        () => CortetsuSpectrum.available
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
    assert log.read_text().count("started") == 4, log.read_text()

print("PASS: the spectrum restarts cava after being switched off and on, and after dying on its own")
