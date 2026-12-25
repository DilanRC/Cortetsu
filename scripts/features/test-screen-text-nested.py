#!/usr/bin/env python3
"""Nested Hyprland at scale 1 and 1.5: a known text and a known QR of the screen are read exactly.

Real grim, tesseract, zbarimg, wl-copy and shell. An area is dragged with the
pointer, «Leer» is pressed on the card, nothing reaches the clipboard until its
own button, and then the clipboard has the same text that was drawn.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
CORTETSU_TEST_SHOT=/path/prefix keeps a picture of the card at each scale.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

TEXT = "No se pudo abrir el archivo de configuración\nerror: tipos distintos en src/main.rs:42\nCópialo y ejecuta: cargo build --release"
LINK = "https://example.com/año?a=1&b=2"
# Where the sample is, from the corner of its output.
SAMPLE = (40, 60, 560, 230)

DRAWN = '''
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property ShellScreen modelData
            screen: modelData
            WlrLayershell.layer: WlrLayer.Top
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; top: true }
            margins { left: %d; top: %d }
            implicitWidth: %d
            implicitHeight: %d
            color: "#101218"
            Text { x: 20; y: 16; text: %s; color: "#e6e6e6"; font.family: "Rubik"; font.pixelSize: 14 }
            Image { x: 20; y: 100; source: "file://%s"; smooth: false }
        }
    }
    IpcHandler {
        target: "reading"
        function said(): string { return JSON.stringify(areaPicker.said); }
        function shot(): string { return areaPicker.shot; }
    }
'''
WHERE = '''
    IpcHandler {
        target: "card"
        function where(name: string): string {
            const find = item => item.objectName === name ? item : Array.from(item.children ?? []).reduce((found, child) => found ?? find(child), null);
            const item = find(root);
            const at = item?.visible ? item.mapToItem(root, item.width / 2, item.height / 2) : null;
            return at ? JSON.stringify([at.x, at.y]) : "null";
        }
    }
}
'''


def main() -> int:
    native = H.REPO / "dist/native/cortetsu-desktop-runtime"
    missing = [tool for tool in ("tesseract", "zbarimg", "magick", "qrencode", "grim", "wl-paste") if not shutil.which(tool)]
    if missing or not native.is_file():
        print(f"BLOCKED: falta {', '.join(missing) or 'dist/native (scripts/build-native.sh)'}", file=sys.stderr)
        return 2
    os.environ["CORTETSU_TEST_SCALES"] = "1,1.5"
    with tempfile.TemporaryDirectory(prefix="czs", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        code = session.base / "code.png"
        subprocess.run(["qrencode", "-s", "3", "-m", "3", "-o", code, LINK], check=True)
        helper = session.base / "bin/cortetsu-area-capture"
        helper.write_text(f'#!/bin/sh\n[ "$1" = --read ] && [ -e "{session.base}/slow" ] && sleep 2.5\nexec "{native}" cortetsu-area-capture "$@"\n')
        helper.chmod(0o755)
        shell = session.shell_dir.resolve()
        main_file, card = shell / "shell.qml", shell / "modules/areapicker/ScreenshotPreview.qml"
        text = main_file.read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + DRAWN % (*SAMPLE, json.dumps(TEXT), code), 1)
        assert "reading" in text
        for line in ("import Quickshell.Io", "import Quickshell.Wayland", "import Quickshell", "import QtQuick"):
            if line + "\n" not in text:
                text = line + "\n" + text
        main_file.write_text(text)
        body = card.read_text().rstrip()
        assert body.endswith("}")
        card.write_text(body[:-1] + WHERE)
        if "import Quickshell.Io" not in body:
            card.write_text("import Quickshell.Io\n" + card.read_text())
        try:
            session.start(outputs=3)

            def paste():
                return subprocess.run(["wl-paste", "-n"], env=session.env(), text=True, capture_output=True, timeout=5).stdout

            def pointer(x, y):
                logical = [(m["x"] + m["width"] / m["scale"], m["y"] + m["height"] / m["scale"]) for m in session.monitors()]
                session.send(f"move {round(x)} {round(y)} {round(max(w for w, _ in logical))} {round(max(h for _, h in logical))}")
                time.sleep(0.08)

            def button(down):
                session.send(f"button {H.BTN_LEFT} {down}")
                time.sleep(0.08)

            def press(output, name):
                spot = H.wait_for(lambda: json.loads(session.ipc("card", "where", name).stdout or "null"), f"el botón {name}")
                layers = [layer for level in session.hjson("layers")[output]["levels"].values() for layer in level
                          if layer["namespace"] == "cortetsu-screenshot-preview"]
                pointer(layers[0]["x"] + spot[0], layers[0]["y"] + spot[1])
                button(1)
                button(0)

            def capture(left, top):
                session.ipc("picker", "open")
                time.sleep(0.8)
                pointer(left + 4, top + 4)
                button(1)
                pointer(left + 200, top + 100)
                pointer(left + SAMPLE[2] - 4, top + SAMPLE[3] - 4)
                button(0)

            def current():
                return session.ipc("reading", "shot").stdout.strip()

            for name, scale in session.scaled.items():
                monitor = next(m for m in session.monitors() if m["name"] == name)
                left, top = monitor["x"] + SAMPLE[0], monitor["y"] + SAMPLE[1]
                for wanted, chosen in ((TEXT, "copyText"), (LINK, "copyCode0")):
                    subprocess.run(["wl-copy", "antes"], env=session.env(), check=True, timeout=5)
                    capture(left, top)
                    shot = Path(H.wait_for(current, "la captura"))
                    start = time.monotonic()
                    press(name, "read")
                    said = H.wait_for(lambda: json.loads(session.ipc("reading", "said").stdout or "null"), "la lectura")
                    took = time.monotonic() - start
                    assert said == {"text": TEXT, "codes": [LINK], "missing": []}, f"{name} a escala {scale}: {said}"
                    if os.environ.get("CORTETSU_TEST_SHOT"):
                        time.sleep(0.4)
                        subprocess.run(["grim", "-o", name, f"{os.environ['CORTETSU_TEST_SHOT']}-{scale}.png"], env=session.env(), check=True, timeout=10)
                    assert paste() == "antes", "nothing is copied before it is asked"
                    press(name, chosen)
                    H.wait_for(lambda: paste() == wanted, f"el portapapeles con {chosen}", timeout=5)
                    H.wait_for(lambda: not shot.exists(), "la captura borrada", timeout=5)
                print(f"escala {scale}: texto y QR exactos; de pulsar «Leer» a verlo, {took:.1f} s")

            # A new one while the old one is being read: the old one is kept.
            kept = lambda: [path for path in session.home.rglob("*.png") if path.stat().st_size > 1000]
            before = len(kept())
            (session.base / "slow").touch()
            capture(left, top)
            old = H.wait_for(current, "la primera captura")
            press(name, "read")
            capture(left, top)
            H.wait_for(lambda: current() not in ("", old), "la segunda captura")
            H.wait_for(lambda: not Path(old).exists() and len(kept()) == before + 1, "la primera, guardada")
            print("una captura sustituida mientras se lee se guarda")
            wrong = [line for line in (session.logs / "qs.log").read_text(errors="replace").splitlines()
                     if "areapicker" in line and any(word in line for word in ("TypeError", "ReferenceError", "Binding loop"))]
            assert not wrong, wrong[:5]
        finally:
            session.stop()
    print("PASS: el texto y el QR de una zona se leen exactos a escala 1 y 1,5, y solo se copian al pedirlo")
    return 0


if __name__ == "__main__":
    sys.exit(main())
