#!/usr/bin/env python3
"""What becomes of a capture while it is drawn on, on the offscreen platform.

- the drawn capture replaces the one underneath only when the helper says it is
  the same size; if it is not, the original and the drawing stay;
- a capture taken meanwhile is saved, and the drawing goes on;
- unplugging the screen moves the editor to another one with what was drawn;
- leaving without saving gives the card back;
- a save that fails says so instead of "saved";
- with a fractional scale the file is still the capture, pixel for pixel.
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
import "modules/areapicker"
import "components/containers"
import "services"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property string first: ""
    function is(actual, expected, label) {
        if (JSON.stringify(actual) === JSON.stringify(expected)) checks++;
        else console.log("EDIT_FAIL", label, JSON.stringify(actual), "wanted", JSON.stringify(expected));
    }
    AreaPicker { id: picker }
    function editor() { return Open.windows["annotation-editor"]?.data[0] ?? null; }
    function card() { return Open.windows["screenshot-preview"]?.data[0] ?? null; }

    // Each step waits for its condition, so a slow machine only takes longer.
    readonly property var steps: [
        [() => true, () => picker.capture("0,0 10x10", CortetsuScreens.screens[0])],
        [() => !!root.card(), () => { root.first = picker.shot; root.card().editRequested(); }],
        [() => !!root.editor(), () => {
            root.is(root.editor().ratio, 1.25, "the ratio is the window's");
            root.editor().shapes = ["one", "two"];
            CortetsuScreens.unplug();
        }],
        [() => root.editor()?.where === "B", () => {
            root.is(root.editor().shapes, ["one", "two"], "the drawing moves to the other screen");
            picker.capture("0,0 20x20", CortetsuScreens.screens[0]);
        }],
        [() => CortetsuToaster.said.length === 1, () => {
            root.is(CortetsuToaster.said[0], "Captura guardada|/Capturas/x.png", "the one taken meanwhile is saved");
            root.is([picker.editing, picker.shot], [true, root.first], "and the drawing goes on");
            root.editor().saving = true;
            root.editor().path = "/tmp/bad.png";
            root.editor().finished(false, true);
        }],
        [() => CortetsuToaster.said.length === 2, () => {
            root.is(CortetsuToaster.said[1], "Captura|No se pudo guardar lo dibujado", "a file of another size is refused");
            root.is([picker.editing, picker.shot, root.editor().saving, root.editor().shapes.length],
                [true, root.first, false, 2], "the original and the drawing stay");
            root.editor().path = "/tmp/good.png";
            root.editor().finished(false, true);
        }],
        [() => !picker.editing && !!root.card(), () => {
            root.is([picker.shot, picker.strokes], ["/tmp/good.png", []], "the drawn one is the capture now");
            root.card().editRequested();
        }],
        [() => !!root.editor(), () => {
            root.is(root.editor().shapes, [], "a new drawing starts empty");
            root.editor().shapes = ["three"];
            root.editor().cancelled();
        }],
        [() => !picker.editing && !!root.card(), () => {
            root.is([picker.shot, picker.strokes], ["/tmp/good.png", []], "leaving gives the card back");
            picker.shot = "/tmp/full.png";
            picker.capture("0,0 30x30", CortetsuScreens.screens[0]);
        }],
        [() => CortetsuToaster.said.length === 3, () => {
            root.is(CortetsuToaster.said[2], "Captura|No se pudo guardar la captura: sigue en /tmp/full.png", "a failed save is said");
            console.log("EDIT_DONE", root.checks);
            Qt.quit();
        }]
    ]
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
            if (root.step >= root.steps.length || !root.steps[root.step][0]()) return;
            root.steps[root.step++][1]();
        }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.log("EDIT_FAIL stopped at step", root.step); Qt.quit(); } }
}
"""

DOUBLES = {
    "modules/CortetsuScreens.qml": """pragma Singleton
import QtQuick
import Quickshell
Singleton { id: root
    property QtObject a: QtObject { property string name: "A" }
    property QtObject b: QtObject { property string name: "B" }
    property var screens: [a, b]
    function unplug() { screens = [b]; a = null; } }
""",
    "modules/CortetsuShellState.qml": """pragma Singleton
import Quickshell
Singleton { property bool screenshotActive: false }
""",
    "services/CortetsuToaster.qml": """pragma Singleton
import Quickshell
Singleton { property var said: []
    function toast(title, text, icon, kind) { said = [...said, `${title}|${text}`]; } }
""",
    "services/CortetsuRecorder.qml": """pragma Singleton
import Quickshell
Singleton { property bool running: false }
""",
    "services/CortetsuProcessLauncher.qml": """pragma Singleton
import Quickshell
Singleton { function openUri(url) {} }
""",
    "components/misc/CustomShortcut.qml": """import QtQuick
QtObject { property string name; property string description; signal pressed() }
""",
    "components/containers/Open.qml": """pragma Singleton
import Quickshell
Singleton { property var windows: ({}) }
""",
    "components/containers/Margins.qml": "import QtQuick\nQtObject { property int bottom; property int right }\n",
    "components/containers/StyledWindow.qml": """import QtQuick
Item { property var screen; property string name; property Margins margins: Margins {}
    property color color; property real devicePixelRatio: 1.25
    Component.onCompleted: Open.windows[name] = this
    Component.onDestruction: if (Open.windows[name] === this) delete Open.windows[name] }
""",
    "modules/areapicker/AnnotationEditor.qml": """import QtQuick
Item { property string source; property string path; property real ratio; property var shapes: []; property bool saving
    readonly property string where: parent?.screen?.name ?? ""
    signal finished(bool copy, bool written); signal cancelled(); signal failed() }
""",
    "modules/areapicker/ScreenshotPreview.qml": """import QtQuick
Item { property string source; property bool busy; property var said
    signal copyRequested(); signal saveRequested(); signal editRequested(); signal discardRequested()
    signal readRequested(); signal backRequested(); signal textRequested(string text); signal linkRequested(string url) }
""",
}

HELPER = """#!/bin/sh
echo "$*" >> "{log}"
case "$1 $2" in
    "--fit /tmp/bad.png") exit 1 ;;
    "--save /tmp/full.png") exit 1 ;;
    --save*) echo /Capturas/x.png ;;
esac
"""


def without_layer_shell(text: str) -> str:
    """The windows are plain items here: no layer shell, no picker per screen."""
    lines = [line for line in text.splitlines()
             if "WlrLayershell" not in line and not line.strip().startswith(("anchors.top:", "anchors.left:", "anchors.bottom:", "anchors.right:"))]
    text = "\n".join(lines)
    start, end = text.index("    Variants {"), text.index("    IpcHandler {")
    return text[:start] + text[end:]


with tempfile.TemporaryDirectory(prefix="cortetsu-edit-") as temporary:
    folder = Path(temporary)
    for name, body in DOUBLES.items():
        (folder / name).parent.mkdir(parents=True, exist_ok=True)
        (folder / name).write_text(body)
    (folder / "modules/areapicker/AreaPicker.qml").write_text(
        without_layer_shell((ROOT / "modules/areapicker/AreaPicker.qml").read_text()))
    (folder / "shell.qml").write_text(SHELL)
    (folder / "run").mkdir(mode=0o700)
    (folder / "bin").mkdir()
    log = folder / "calls.log"
    fake = folder / "bin/cortetsu-area-capture"
    fake.write_text(HELPER.format(log=log))
    fake.chmod(0o755)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(folder / "run"), "HOME": str(folder),
           "PATH": f"{folder / 'bin'}:{os.environ['PATH']}", "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    assert "EDIT_DONE 10" in output, output[-4000:]
    for marker in ("EDIT_FAIL", "TypeError", "ReferenceError", "Unable to assign"):
        assert marker not in output, output[-4000:]
    calls = log.read_text().splitlines()
    first = calls[0].rsplit(" ", 1)[1]
    assert f"--fit /tmp/bad.png {first}" in calls and "--discard /tmp/bad.png" in calls, calls
    # The original goes after the drawn one was accepted, never before.
    assert calls.index(f"--discard {first}") > calls.index(f"--fit /tmp/good.png {first}"), calls

# The gate runs this suite at 1; the file has to be right with a fractional scale too.
tests = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(ROOT / "tests/qml/areapicker/tst_AnnotationEditor.qml")],
                       text=True, capture_output=True, timeout=120,
                       env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_SCALE_FACTOR": "1.25"})
assert tests.returncode == 0, "\n".join(line for line in tests.stdout.splitlines() if not line.startswith("QWARN"))[-3000:]

print("PASS: a capture is never lost while it is drawn on")
