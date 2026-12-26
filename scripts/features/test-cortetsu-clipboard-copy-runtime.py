#!/usr/bin/env python3
"""The clipboard history reports an image as copied only when wl-copy took it."""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
SHELL = r'''import QtQuick
import Quickshell
import Quickshell.Io
import "modules/clipboard"
ShellRoot {
    id: shell
    property var closed: []
    property var pastes: []
    readonly property var content: loader.item
    property int finished: -1
    Process {
        id: copier
        onExited: code => shell.finished = code
    }
    FloatingWindow {
        implicitWidth: 800; implicitHeight: 600
        Loader {
            id: loader
            anchors.fill: parent
            sourceComponent: Content {
                screen: null
                clipboardVisible: false
                imageCopy: copier
                requestPaste: image => shell.pastes = shell.pastes.concat(image)
                screenState: QtObject {
                    property var cortetsuState: QtObject {
                        function setRetained(name, value) { shell.closed = shell.closed.concat(name); }
                    }
                }
            }
        }
    }
    function check(condition, message) {
        if (!condition) {
            console.log("CLIPBOARD_FAIL", message, "| status:", content?.statusText, "| closed:", shell.closed);
            Qt.exit(1);
        }
        return condition;
    }
    property int step: 0
    Timer {
        interval: 1200; running: true; repeat: true
        onTriggered: {
            const dir = Quickshell.env("FIXTURE");
            switch (shell.step++) {
            case 0:
                content.copyEntry({ item: { value: "", filePath: dir + "/gone.png" } });
                shell.check(content.statusText !== "Copiado", "a copy is not reported before it ran");
                break;
            case 1:
                if (!shell.check(content.statusText === "No se pudo copiar la imagen", "a missing file is reported")) return;
                if (!shell.check(shell.closed.length === 0, "the panel stays open after a failure")) return;
                content.copyEntry({ item: { value: "", filePath: dir + "/here.png" } });
                break;
            case 2:
                if (!shell.check(content.statusText === "Copiado", "an image wl-copy took is reported")) return;
                if (!shell.check(shell.closed.length === 1, "the panel closes after a copy")) return;
                if (!shell.check(shell.pastes.length === 0, "a copy does not paste")) return;
                copier.environment = ({ "COPY_DELAY": "3" });
                shell.finished = -1;
                content.copyEntry({ item: { value: "", filePath: dir + "/here.png" } });
                break;
            case 3:
                content.copyEntry({ item: { value: "texto", filePath: null } });
                if (!shell.check(content.statusText === "Copiando la imagen…", "a second copy waits for the first")) return;
                loader.active = false;
                break;
            case 4: case 5:
                break;
            case 6:
                if (!shell.check(shell.finished === 0, "a copy finishes after its panel is unloaded")) return;
                copier.environment = ({ "COPY_EXIT": "1" });
                loader.active = true;
                shell.closed = [];
                content.copyEntry({ item: { value: "texto", filePath: null } }, true);
                break;
            case 7:
                if (!shell.check(content.statusText === "No se pudo copiar" && shell.closed.length === 0 && shell.pastes.length === 0,
                    "text wl-copy did not take is not pasted: what is there is something else")) return;
                copier.environment = ({});
                content.copyEntry({ item: { value: "texto", filePath: null } }, true);
                break;
            case 8:
                if (!shell.check(shell.closed.length === 1 && String(shell.pastes) === "false", "text is pasted once copied")) return;
                content.copyEntry({ item: { value: "", filePath: Quickshell.env("FIXTURE") + "/here.png" } }, true);
                break;
            case 9:
                if (!shell.check(String(shell.pastes) === "false,true", "an image is pasted as an image")) return;
                // Two entries with one file: it stays while either does.
                const shared = { value: "", recorded: "1", filePath: content.imageFolder + "a.png", pinned: false };
                content.forgetImages([shared], [Object.assign({}, shared, { pinned: true })]);
                if (!shell.check(content.forgottenImages.length === 0, "a file another entry uses is not deleted")) return;
                for (const path of ["/etc/passwd", content.imageFolder, content.imageFolder + "x/y.png", "null"])
                    content.forgetImages([{ filePath: path }], []);
                if (!shell.check(content.forgottenImages.length === 0, "only clipse's own files")) return;
                content.forgottenImages = [];
                // The folder of the history is read-only: the save fails.
                content.history = [shared];
                content.clearNonPinned();
                break;
            case 10:
                if (!shell.check(content.statusText === "No se pudo guardar el historial" && content.forgottenImages.length === 0,
                    "nothing is deleted when the history was not saved")) return;
                console.log("CLIPBOARD_PASS");
                Qt.quit();
            }
        }
    }
}
'''

with tempfile.TemporaryDirectory(prefix="ct-clip-") as temp:
    tree = Path(temp)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, tree / name)
    content = tree / "modules/clipboard/Content.qml"
    content.write_text(content.read_text().replace(
        "required property ShellScreen screen", "required property var screen"))
    (tree / "shell.qml").write_text(SHELL)
    home = tree / "home"
    binaries = home / "bin"
    binaries.mkdir(parents=True)
    # Like the real one, it leaves a child behind to serve the selection.
    fake = binaries / "wl-copy"
    fake.write_text("#!/bin/sh\ncat > /dev/null\nsleep ${COPY_DELAY:-0}\n(sleep 5) &\nexit ${COPY_EXIT:-0}\n")
    fake.chmod(0o755)
    (tree / "here.png").write_bytes(b"\x89PNG\r\n\x1a\n")
    images = home / ".config/clipse/tmp_files"
    images.mkdir(parents=True)
    (images / "a.png").write_bytes(b"\x89PNG")
    images.parent.chmod(0o555)
    runtime = home / "runtime"
    runtime.mkdir(mode=0o700)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / "state"),
           "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(runtime),
           "PATH": f"{binaries}:{os.environ['PATH']}", "FIXTURE": str(tree),
           "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent"}
    for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DISPLAY"):
        env.pop(key, None)
    result = subprocess.run(["quickshell", "-p", str(tree / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    images.parent.chmod(0o755)
    assert result.returncode == 0 and "CLIPBOARD_PASS" in output, output
    assert (images / "a.png").exists(), "an image was deleted though its entry is still in the history"
print("PASS: an image from the clipboard history is reported as copied only when wl-copy took it")
