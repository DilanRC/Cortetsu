#!/usr/bin/env python3
"""Nested Hyprland, two outputs: a click in the Hub goes to the agent that waits.

Two kitty windows run a stand-in of Claude Code that calls, as it does, the
command that `cortetsu-waiting connect` wrote. The one behind, in the other
output, appears in the Hub; the one in front does not. A real click on the sign
goes to that output and that window; going there by oneself also clears it, and
so does closing the window.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

NATIVE = next((path for path in (H.REPO / "cortetsu/desktop-runtime-rs/target/release/cortetsu-desktop-runtime",
                                 H.REPO / "dist/native/cortetsu-desktop-runtime") if path.is_file()), None)
SIGN = '''
    IpcHandler {
        target: "waitingtest"
        function find(item: var): var {
            if (item?.objectName === "statusWaiting") return item;
            for (const child of item?.children ?? []) {
                const hit = find(child);
                if (hit) return hit;
            }
            return null;
        }
        // Label and rectangle, in layout coordinates, on the focused screen.
        function sign(): string {
            const state = CortetsuShellState.forActive();
            const hub = state?.cortetsuState?.bottomHub;
            const item = find(hub?.contentItem);
            const at = item ? hub.statusButtonRect(item) : null;
            return JSON.stringify(at?.width > 0 ? [item.label, state.modelData.x + at.x, state.modelData.y + at.y, at.width, at.height] : null);
        }
    }
'''
AGENT = '''#!/bin/sh
while read -r event; do
    printf '{"session_id": "%s", "hook_event_name": "%s", "cwd": "/x/%s"}' "$1" "$event" "$1" | sh -c "$(cat "$HOME/order")"
done < "$HOME/$1.fifo"
'''


class Agent:
    def __init__(self, session, name, output):
        self.session, self.name = session, name
        session.focus_monitor(output)
        fifo = session.home / f"{name}.fifo"
        subprocess.run(["mkfifo", str(fifo)], check=True)
        self.process = subprocess.Popen(["kitty", "--config", "NONE", "-o", "confirm_os_window_close=0", "--class", name,
                                         str(session.home / "claude"), name], env=session.env(),
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        session.extra_clients.append(self.process)
        self.fifo = fifo.open("w")
        self.address = H.wait_for(lambda: next((c["address"] for c in session.hjson("clients") if c["class"] == name), None), name)
        time.sleep(0.5)

    def tells(self, event):
        self.fifo.write(event + "\n")
        self.fifo.flush()

    def focus(self):
        self.session.hyprctl("dispatch", f'hl.dsp.focus({{ window = "address:{self.address}" }})')
        H.wait_for(self.focused, f"foco en {self.name}")

    def focused(self):
        return self.session.hjson("activewindow").get("address") == self.address


def main() -> int:
    if not (NATIVE and shutil.which("kitty")):
        print("BLOCKED: hacen falta kitty y cortetsu-desktop-runtime compilado", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="czw", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve()
        text = (shell / "shell.qml").read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + SIGN, 1)
        assert SIGN in text
        for line in ("import Quickshell.Io", 'import "modules"'):
            if line not in text:
                text = line + "\n" + text
        (shell / "shell.qml").write_text(text)
        preferences = session.home / ".config/cortetsu/preferences.json"
        preferences.parent.mkdir(parents=True, exist_ok=True)
        preferences.write_text(json.dumps({"schema": 1, "waitingAgents": ["claude"]}))
        helper = f'#!/bin/sh\nexec "{NATIVE}" cortetsu-waiting "$@"\n'
        local = session.home / ".local/bin"
        local.mkdir(parents=True)
        for path, body in ((session.base / "bin/cortetsu-waiting", helper), (local / "cortetsu-waiting", helper), (session.home / "claude", AGENT)):
            path.write_text(body)
            path.chmod(0o755)
        try:
            session.start(outputs=3)
            subprocess.run(["cortetsu-waiting", "connect", "claude"], env=session.env(), check=True, stdout=subprocess.DEVNULL)
            settings = json.loads((session.home / ".claude/settings.json").read_text())
            (session.home / "order").write_text(settings["hooks"]["Stop"][0]["hooks"][0]["command"])
            first, second = session.headless()[:2]

            def sign():
                return json.loads(session.ipc("waitingtest", "sign").stdout)

            away, here = Agent(session, "lejos", first), Agent(session, "delante", second)
            here.focus()
            assert sign() is None
            here.tells("Stop")
            time.sleep(1)
            assert sign() is None, "the one in front is not waited for"
            asked = time.monotonic()
            away.tells("Notification")
            H.wait_for(lambda: (s := sign()) and s[0] == "lejos", "la señal en el Hub", timeout=5)
            print(f"señal en {time.monotonic() - asked:.2f} s")
            assert session.focused_monitor() == second
            time.sleep(0.6)  # the pill opens
            _, x, y, width, height = sign()
            session.click(round(x + width / 2), round(y + height / 2))
            H.wait_for(away.focused, "la ventana que espera", timeout=5)
            assert session.focused_monitor() == first, session.focused_monitor()
            H.wait_for(lambda: sign() is None, "la señal retirada", timeout=5)

            # Without the Hub: whoever goes there has seen it.
            here.tells("Stop")
            H.wait_for(lambda: (s := sign()) and s[0] == "delante", "la otra sesión", timeout=5)
            here.focus()
            H.wait_for(lambda: sign() is None, "vista sin pasar por el Hub", timeout=5)
            # Back to the same window after an empty workspace is also seeing it.
            space = session.hjson("activeworkspace")["id"]
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{space + 4}" }})')
            H.wait_for(lambda: not here.focused(), "un escritorio vacío")
            here.tells("Stop")
            H.wait_for(sign, "la señal desde el escritorio vacío", timeout=5)
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{space}" }})')
            H.wait_for(here.focused, "la vuelta")
            H.wait_for(lambda: sign() is None, "vista al volver", timeout=5)
            # Its window closed: nobody waits there.
            away.tells("Notification")
            H.wait_for(sign, "la señal de nuevo", timeout=5)
            away.process.terminate()
            H.wait_for(lambda: sign() is None, "la ventana cerrada", timeout=5)
        finally:
            session.stop()
    print("PASS: el Hub dice qué sesión espera, un clic lleva a su pantalla y su ventana, y verla la retira")
    return 0


if __name__ == "__main__":
    sys.exit(main())
