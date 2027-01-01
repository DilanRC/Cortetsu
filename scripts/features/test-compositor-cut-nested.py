#!/usr/bin/env python3
"""A window that closes while the shell hears nothing from Hyprland (7.2 F06).

Hyprland drops a listener with 64 events waiting, so the nested shell is
stopped while the workspace changes many times and goes on deaf: that is the
real cut, not a double. With the switcher up, the chosen window closes and the
workspace changes; when the shell listens again in a burst, the card is gone,
the next one is chosen, letting go lands on a window that exists and there is
one listener.
"""
import json
import os
import signal
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
import launcher_harness as H  # noqa: E402


def main(session: H.Session) -> None:
    session.start(outputs=2)
    session.focus_monitor(session.headless()[0])
    pid = session.shell.pid

    def go(workspace: int) -> None:
        session.hyprctl("dispatch", f"hl.dsp.focus({{ workspace = {workspace} }})")

    def switcher() -> dict:
        return json.loads(session.ipc("switcher", "inspect").stdout)

    def listeners() -> int:
        # Sockets of the shell connected to the event socket of this Hyprland.
        rows = [line.split() for line in H.subprocess.run(["ss", "-xHp"], text=True, capture_output=True, check=True).stdout.splitlines()]
        mine = {row[5] for row in rows if f"pid={pid}," in row[-1]}
        return sum(row[4].endswith(".socket2.sock") and row[7] in mine for row in rows)

    names = ("alpha", "beta", "gamma")
    where = {}
    for at, name in enumerate(names, 1):
        go(at)
        time.sleep(0.2)
        session.start_client(name, f"{name}.txt", click=False)
        where[name] = session.hjson("activewindow")["address"]
    assert listeners() == 1, f"oyentes al empezar: {listeners()}"

    os.kill(pid, signal.SIGSTOP)
    try:
        for turn in range(90):
            go(1 + turn % 3)
        go(3)
    finally:
        os.kill(pid, signal.SIGCONT)
    time.sleep(1)
    assert listeners() == 0, "Hyprland no soltó al shell: no hay corte que probar"

    session.ipc("switcher", "next")
    state = H.wait_for(lambda: (s := switcher())["visible"] and s, "conmutador abierto", 5)
    chosen = state["entries"][state["index"]]
    rest = [e["address"] for e in state["entries"] if e["address"] != chosen["address"]]
    assert len(rest) == 2, state
    session.hyprctl("dispatch", f'hl.dsp.window.close({{ window = "address:{chosen["address"]}" }})')
    H.wait_for(lambda: chosen["address"] not in [c["address"] for c in session.hjson("clients")], "ventana cerrada", 5)
    go(5)
    for turn in range(8):
        go(4 + turn % 2)
    state = H.wait_for(lambda: (s := switcher()) and chosen["address"] not in [e["address"] for e in s["entries"]] and s,
                       f"la tarjeta de {chosen['class']} se retira", 8)
    assert [e["address"] for e in state["entries"]] == rest and state["open"], state
    heir = state["entries"][state["index"]]["address"]
    assert heir == rest[1], f"la elegida es la que ocupa su sitio: {state}"
    assert session.hjson("activeworkspace")["id"] == 5, "reconectar no cambia de espacio"
    assert listeners() == 1, f"oyentes al volver: {listeners()}"
    session.ipc("switcher", "commit")
    H.wait_for(lambda: session.hjson("activewindow").get("address") == heir, "foco en la vecina", 5)
    print("ok  la candidata cerrada durante el corte se retira, la vecina recibe el foco y queda un solo oyente", flush=True)

    # Once more by the shell's own events: nothing doubled.
    session.start_client("delta", "delta.txt", click=False)
    session.ipc("switcher", "next")
    H.wait_for(lambda: len(switcher()["entries"]) == 3, "la ventana nueva está", 5)
    session.ipc("switcher", "cancel")
    assert listeners() == 1, listeners()
    print("PASS: un corte de Hyprland no deja destinos fantasma ni oyentes de más", flush=True)


if __name__ == "__main__":
    missing = H.missing_tools() + ([] if H.shutil.which("kitty") else ["kitty"])
    if not os.environ.get("WAYLAND_DISPLAY") or missing:
        print(f"SKIP: falta una sesión Wayland o {', '.join(missing)}")
        sys.exit(0)
    with tempfile.TemporaryDirectory(prefix="czc", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        try:
            main(session)
        finally:
            session.stop()
