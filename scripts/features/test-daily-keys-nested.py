#!/usr/bin/env python3
"""The keys of every hour, pressed in a nested Hyprland with the real shell.

- What is typed right after SUPER goes to the launcher, not to the window.
- SUPER+D, SUPER+V, SUPER+. and Print reach the shell without a program.
- SUPER+J changes the split.
- Alt+Tab released at once, at any speed, never leaves the switcher waiting.
- The clipboard outlives the application that filled it, except a password.
- Enter or a double click in the clipboard history pastes in the window that had
  the keyboard, and an image
  goes from the disk with its entry.

The harness turns every `exec_cmd` bind into nothing, so a key that still went
through a program would do nothing here.
"""
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
import launcher_harness as H  # noqa: E402

ESC, TAB, ENTER, SHIFT, ALT, SUPER, PRINT = 1, 15, 28, 42, 56, 125, 99
D, J, V, DOT, B, R = 32, 36, 47, 52, 48, 19
EXECS = (ROOT / "dotfiles/home/.config/hypr/hyprland/execs.lua").read_text(encoding="utf-8")
PERSIST = re.search(r"\[\[(wl-clip-persist .+?)\]\]", EXECS).group(1)

NATIVE = next((path for path in (ROOT / "dist/native/cortetsu-desktop-runtime",
                                 ROOT / "cortetsu/desktop-runtime-rs/target/release/cortetsu-desktop-runtime") if path.is_file()), None)


def main(session: H.Session) -> None:
    # The one that changes the clipboard history (services/ClipboardGuard.qml).
    helper = session.base / "bin/cortetsu-privacy"
    helper.write_text(f'#!/bin/sh\nexec "{NATIVE}" cortetsu-privacy "$@"\n')
    helper.chmod(0o755)
    session.start(outputs=2)
    home = session.headless()[0]
    session.focus_monitor(home)
    env = session.env()
    sink = session.start_client("kitty", "typed.txt")

    def layers() -> str:
        return session.hyprctl("layers", "-j")

    def switcher() -> dict:
        return json.loads(session.ipc("switcher", "inspect").stdout)

    def wl(*command: str, data: bytes = b"", **extra) -> subprocess.CompletedProcess:
        return subprocess.run(command, input=data, env=env, capture_output=True, timeout=10, **extra)

    # The first opening compiles the launcher; the ones of every day do not.
    for _ in range(2):
        session.tap(SUPER)
        H.wait_for(session.launcher_open, "launcher abierto", 10)
        time.sleep(0.4)
        session.tap(ESC)
        H.wait_for(lambda: not session.launcher_open(), "launcher cerrado", 5)
        time.sleep(0.4)
    lost = []
    for _ in range(8):
        before = len(sink.read_text())
        session.tap(SUPER)
        time.sleep(0.04)
        session.tap(B)
        session.tap(R)
        time.sleep(0.5)
        assert session.launcher_open(), "SUPER no abrió el lanzador"
        session.tap(ESC)
        time.sleep(0.2)
        if session.launcher_open():
            session.tap(ESC)
        H.wait_for(lambda: not session.launcher_open(), "launcher cerrado", 5)
        time.sleep(0.3)
        lost.append(sink.read_text()[before:].replace("\x1b", ""))
    # Through a program (the old way) every round lost its first letter; one
    # slow frame on a loaded machine is not that.
    assert sum(map(bool, lost)) <= 3, f"letras tras SUPER que fueron a la ventana: {lost}"
    print(f"ok  40 ms después de SUPER se escribe en el lanzador ({sum(map(bool, lost))} de 8 rondas con pérdida)", flush=True)

    shown = session.ipc("customDock", "isShown").stdout.strip()
    session.chord(SUPER, D)
    H.wait_for(lambda: session.ipc("customDock", "isShown").stdout.strip() != shown, "SUPER+D", 5)
    session.chord(SUPER, D)
    H.wait_for(lambda: session.ipc("customDock", "isShown").stdout.strip() == shown, "SUPER+D de vuelta", 5)
    session.chord(SUPER, DOT)
    H.wait_for(session.launcher_open, "SUPER+.", 5)
    session.chord(SUPER, DOT)
    H.wait_for(lambda: not session.launcher_open(), "SUPER+. de vuelta", 5)
    session.tap(PRINT)
    H.wait_for(lambda: "area-picker" in layers(), "Impr", 5)
    time.sleep(0.5)
    session.tap(ESC)
    H.wait_for(lambda: "area-picker" not in layers(), "Impr cerrado", 5)
    print("ok  SUPER+D, SUPER+. e Impr llegan al shell sin lanzar un programa", flush=True)

    session.start_client("beta", "beta.txt")

    def shape() -> list:
        return sorted((c["class"], *c["size"]) for c in session.hjson("clients"))

    first = shape()
    session.chord(SUPER, J)
    H.wait_for(lambda: shape() != first, "SUPER+J cambia la división", 3)
    session.chord(SUPER, J)
    H.wait_for(lambda: shape() == first, "SUPER+J la devuelve", 3)
    print("ok  SUPER+J cambia la división", flush=True)

    def active() -> str:
        return (session.hjson("activewindow") or {}).get("class", "")

    for held in (0, 0.002, 0.005, 0.008, 0.012, 0.016, 0.025, 0.04, 0.08) * 3:
        was = active()
        session.send(f"key {ALT} 1")
        time.sleep(0.03)
        session.send(f"key {TAB} 1")
        time.sleep(held)
        session.send(f"key {ALT} 0")
        session.send(f"key {TAB} 0")
        time.sleep(0.45)
        state = switcher()
        assert not state["open"], f"Alt+Tab soltado a {held * 1000:.0f} ms dejó el selector esperando"
        assert active() != was, f"Alt+Tab soltado a {held * 1000:.0f} ms no cambió de ventana"
    # The other way round, let go at once too.
    for _ in range(3):
        for key, value in ((SHIFT, 1), (ALT, 1), (TAB, 1), (ALT, 0), (TAB, 0), (SHIFT, 0)):
            session.send(f"key {key} {value}")
        time.sleep(0.45)
        assert not switcher()["open"], "Mayús+Alt+Tab dejó el selector esperando"
    # Held, it stays; opened by IPC with no Alt at all, it stays too.
    session.send(f"key {ALT} 1")
    session.tap(TAB)
    time.sleep(0.6)
    assert switcher()["open"], "con Alt pulsado el selector sigue"
    session.send(f"key {ALT} 0")
    H.wait_for(lambda: not switcher()["open"], "suelta de Alt", 3)
    time.sleep(0.3)
    session.ipc("switcher", "next")
    time.sleep(0.6)
    assert switcher()["open"], "abierto por IPC espera una elección"
    session.ipc("switcher", "cancel")
    time.sleep(0.3)
    print("ok  Alt+Tab confirma siempre, se suelte cuando se suelte", flush=True)

    persist = subprocess.Popen(["sh", "-c", f"exec {PERSIST}"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        time.sleep(0.5)

        def copy_and_die(data: bytes, *flags: str) -> None:
            owner = subprocess.Popen(["wl-copy", "--foreground", *flags], stdin=subprocess.PIPE, env=env)
            owner.stdin.write(data)
            owner.stdin.close()
            time.sleep(0.6)
            owner.kill()
            owner.wait()
            time.sleep(0.2)

        copy_and_die("ñandú €".encode())
        assert wl("wl-paste", "-n").stdout.decode() == "ñandú €", "el texto murió con su aplicación"
        image = bytes(range(256)) * 400
        copy_and_die(image, "--type", "image/png")
        assert wl("wl-paste", "-n", "--type", "image/png").stdout == image, "la imagen murió con su aplicación"
        copy_and_die(b"clave-secreta", "--sensitive")
        assert b"clave-secreta" not in wl("wl-paste", "-n").stdout, "una contraseña sobrevivió a su aplicación"
        assert persist.poll() is None
        print("ok  lo copiado sobrevive a su aplicación; una contraseña no", flush=True)

        history = session.home / ".config/clipse/clipboard_history.json"
        history.parent.mkdir(parents=True, exist_ok=True)
        history.write_text(json.dumps({"clipboardHistory": [
            {"value": "segundo", "recorded": "2026-01-01 10:00:00.1", "filePath": "null", "pinned": False},
            {"value": "primero €", "recorded": "2026-01-01 11:00:00.1", "filePath": "null", "pinned": False}]}))
        subprocess.run(["wl-copy", "OTRA COSA"], env=env, timeout=5)
        session.hyprctl("dispatch", 'hl.dsp.focus({ window = "class:^kitty$" })')
        H.wait_for(lambda: active() == "kitty", "foco en kitty", 3)

        def is_open() -> bool:
            return session.ipc("clipboard", "isOpen").stdout.strip() == "true"

        for expected, down in (("primero €", 0), ("segundo", 1)) * 3:
            size = len(sink.read_text())
            session.chord(SUPER, V)
            H.wait_for(is_open, "SUPER+V", 5)
            time.sleep(0.5)
            for _ in range(down):
                session.tap(108)
            session.tap(ENTER)
            H.wait_for(lambda: not is_open(), "el panel se cierra al pegar", 5)
            time.sleep(0.6)
            got = sink.read_text()[size:]
            assert got == expected, f"Intro pegó {got!r} y no {expected!r}"
        # The mouse: the card is over the other window, and it still pastes in the
        # one that had the keyboard; one click only selects.
        screen = session.area(next(m for m in session.monitors() if m["name"] == home))
        middle, top = screen["x"] + screen["width"] // 2, screen["y"] + max(32, (screen["height"] - min(770, screen["height"] - 96)) // 2)
        other = session.base / "beta.txt"
        for x in (middle - 300, middle + 100):
            size, stray = len(sink.read_text()), len(other.read_text())
            session.chord(SUPER, V)
            H.wait_for(is_open, "SUPER+V", 5)
            time.sleep(0.5)
            session.click(x, top + 215)
            if shot := os.environ.get("CORTETSU_TEST_SHOTS"):
                subprocess.run(["grim", "-o", home, f"{shot}/clic.png"], env=env, timeout=8)
            time.sleep(0.8)
            assert is_open(), "un solo clic cerró el panel"
            session.click(x, top + 215)
            session.click(x, top + 215)
            H.wait_for(lambda: not is_open(), "el doble clic cierra el panel", 5)
            time.sleep(0.6)
            got = (sink.read_text()[size:], other.read_text()[stray:])
            assert got == ("primero €", ""), f"el doble clic en {x} dejó {got} en (la ventana activa, la otra)"
            session.hyprctl("dispatch", 'hl.dsp.focus({ window = "class:^kitty$" })')
            time.sleep(0.2)
        print("ok  el doble clic pega en la ventana que tenía el teclado", flush=True)

        size = len(sink.read_text())
        session.chord(SUPER, V)
        H.wait_for(is_open, "SUPER+V", 5)
        time.sleep(0.5)
        session.chord(29, 25)
        H.wait_for(lambda: [entry["value"] for entry in json.loads(history.read_text())["clipboardHistory"] if entry["pinned"]] == ["primero €"], "Ctrl+P fija desde la búsqueda", 3)
        session.send(f"key {SHIFT} 1")
        session.tap(ENTER)
        session.send(f"key {SHIFT} 0")
        H.wait_for(lambda: not is_open(), "el panel se cierra al copiar", 5)
        time.sleep(0.5)
        assert sink.read_text()[size:] == "", "Mayús+Intro solo copia"
        assert wl("wl-paste", "-n").stdout.decode() == "primero €"

        # An image goes with its entry: a pinned one stays, and so does a file that
        # is not clipse's, whatever the history says.
        folder = history.parent / "tmp_files"
        folder.mkdir(exist_ok=True)
        alien = session.home / "mia.png"
        for path in (one := folder / "uno.png", two := folder / "dos.png", pinned := folder / "fija.png", alien):
            path.write_bytes(image)
        history.write_text(json.dumps({"clipboardHistory": [
            {"value": path.name, "recorded": f"2026-01-01 1{hour}:00:00.1", "filePath": str(path), "pinned": path == pinned}
            for hour, path in enumerate((pinned, alien, two, one))]}))
        session.chord(SUPER, V)
        H.wait_for(is_open, "SUPER+V", 5)
        time.sleep(0.6)
        session.tap(111)
        H.wait_for(lambda: not one.exists(), "Supr borra la imagen de esa entrada", 5)
        assert two.exists() and pinned.exists() and alien.exists(), "Supr borró de más"
        monitor = session.area(next(m for m in session.monitors() if m["name"] == home))
        clear = (monitor["x"] + monitor["width"] // 2 + 389, monitor["y"] + max(32, (monitor["height"] - min(770, monitor["height"] - 96)) // 2) + 55)
        session.click(*clear)
        time.sleep(0.4)
        assert two.exists(), "Limpiar pide una segunda pulsación"
        session.click(*clear)
        H.wait_for(lambda: not two.exists(), "Limpiar borra las imágenes", 5)
        time.sleep(0.3)
        assert pinned.exists() and alien.exists(), "Limpiar borró una fijada o un archivo ajeno"
        session.tap(ESC)
        H.wait_for(lambda: not is_open(), "Escape", 5)
        print("ok  una imagen se borra del disco con su entrada, y nada más", flush=True)

        # On an empty workspace the last window is out of sight: only copied.
        workspace = session.hjson("activeworkspace")["id"]
        session.hyprctl("dispatch", f"hl.dsp.focus({{ workspace = {workspace + 3} }})")
        time.sleep(0.4)
        size = len(sink.read_text())
        session.chord(SUPER, V)
        H.wait_for(is_open, "SUPER+V", 5)
        time.sleep(0.5)
        session.tap(ENTER)
        H.wait_for(lambda: not is_open(), "el panel se cierra", 5)
        time.sleep(0.7)
        assert sink.read_text()[size:] == "", "pegó en una ventana de otro escritorio"
        print("ok  Intro pega en la ventana de debajo y Mayús+Intro solo copia", flush=True)
    finally:
        persist.kill()
        persist.wait()


if missing := [*H.missing_tools(), *(tool for tool in ("wl-copy", "wl-paste", "wl-clip-persist")
               if subprocess.run(["which", tool], capture_output=True).returncode)]:
    print(f"SKIP: faltan {', '.join(missing)}")
    sys.exit(77)
with tempfile.TemporaryDirectory(prefix="ctdk-", dir="/tmp") as temporary:
    nested = H.Session(Path(temporary))
    try:
        main(nested)
    finally:
        nested.stop()
print("PASS: las teclas de cada hora responden a la primera")
