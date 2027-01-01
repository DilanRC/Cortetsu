#!/usr/bin/env python3
"""Nested Hyprland, two outputs: `>proy` opens a project's windows together, and `>tmux` goes to its terminal.

The real launcher services call the real `cortetsu-project`. The editor and
the browser are kitty windows with the class, the title and the manners of the
real ones (the editor takes a while to open and focuses the window it already
has); the terminal and tmux are the real ones, tmux with a server of its own.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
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

NATIVE = next((path for path in (H.REPO / "dist/native/cortetsu-desktop-runtime",
                                 H.REPO / "cortetsu/desktop-runtime-rs/target/release/cortetsu-desktop-runtime") if path.is_file()), None)
PROBE = '''
    IpcHandler {
        target: "projecttest"
        readonly property var list: ({ screenState: { launcher: true } })
        function space(parts: string): void { CortetsuConfig.projectSpace = parts ? parts.split(",") : []; }
        function open(path: string): void { Projects.open({ path: path, exe: Quickshell.env("HOME") + "/editor/code", ide: "VS Code" }); }
        // Enter on a row; what it says; whether the launcher is still open.
        function choose(path: string, exe: string): void {
            list.screenState.launcher = true;
            Projects.choose({ path: path, exe: Quickshell.env("HOME") + "/editor/" + exe, ide: "VS Code" }, () => list.screenState.launcher = false);
        }
        function said(path: string): string { return JSON.stringify([list.screenState.launcher, Projects.describe({ path: path, ide: "VS Code" })]); }
        function ask(text: string): void { TmuxSessions.update(TmuxSessions.prefixFor() + text); }
        function leave(): void { TmuxSessions.update(""); }
        function sessions(): string { return JSON.stringify({ status: TmuxSessions.status, rows: TmuxSessions.results.map(row => [row.name, row.desc]) }); }
        function go(index: int): void { TmuxSessions.results[index].onClicked(list); }
    }
'''
KITTY = 'kitty --config NONE -o confirm_os_window_close=0 -o close_on_child_death=yes'
SCRIPTS = {
    # Visual Studio Code: a second call on an open folder only focuses it.
    "home/editor/code": f'''#!/bin/sh
echo "$1" >> "$HOME/editor.log"
name=$(basename "$1" .code-workspace)
address=$(hyprctl clients -j | python3 -c 'import json,sys; print(next((c["address"] for c in json.load(sys.stdin) if c["class"] == "Code" and c["title"].startswith(sys.argv[1] + " - ")), ""))' "$name")
[ -n "$address" ] && exec hyprctl dispatch "hl.dsp.focus({{ window = \\"address:$address\\" }})"
sleep "$(cat "$HOME/editor.delay" 2>/dev/null || echo 0.3)"
exec {KITTY} --class Code --title "$name - Visual Studio Code" sleep 600
''',
    "bin/navegador": f'''#!/bin/sh
echo "$*" >> "$HOME/browser.log"
exec {KITTY} --class navegador-web --title Pagina sleep 600
''',
    # Never the server of whoever runs this.
    "bin/tmux": '#!/bin/sh\nTMUX_TMPDIR="$HOME" exec /usr/bin/tmux "$@"\n',
    "bin/xdg-settings": "#!/bin/sh\necho navegador-web.desktop\n",
    # The real one puts each program in a scope of systemd, that is not here.
    "bin/cortetsu-launch-persistent": '''#!/bin/sh
while [ "$1" != "--" ]; do [ "$1" = "--working-directory" ] && cd "$2"; shift; done
shift
exec setsid "$@"
''',
}


def main() -> int:
    if not (NATIVE and all(map(shutil.which, ("kitty", "tmux", "git")))):
        print("BLOCKED: hacen falta kitty, tmux, git y cortetsu-desktop-runtime compilado", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="czp", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve()
        text = (shell / "shell.qml").read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
        assert PROBE in text
        for line in ("import Quickshell.Io", 'import "modules"', 'import "modules/launcher/services"'):
            if line not in text:
                text = line + "\n" + text
        (shell / "shell.qml").write_text(text)
        preferences = session.home / ".config/cortetsu/preferences.json"
        preferences.parent.mkdir(parents=True, exist_ok=True)
        preferences.write_text(json.dumps({"schema": 1, "terminalCommand": ["kitty", "--config", "NONE", "-o", "confirm_os_window_close=0"]}))
        SCRIPTS["bin/cortetsu-project"] = f'#!/bin/sh\necho "$1" >> "$HOME/helper.log"\nexec "{NATIVE}" cortetsu-project "$@"\n'
        for name, body in SCRIPTS.items():
            path = session.base / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(body)
            path.chmod(0o755)
        (session.base / "share/applications/navegador-web.desktop").write_text(
            "[Desktop Entry]\nType=Application\nName=Navegador\nExec=navegador %U\n")
        work = session.home / "work"
        for name in ("tienda", "api", "lento", "uno", "dos"):
            (work / name).mkdir(parents=True)
        subprocess.run(["git", "init", "-q", str(work / "tienda")], check=True)
        subprocess.run(["git", "-C", str(work / "tienda"), "remote", "add", "origin", "https://yo:secreto@github.com/yo/tienda.git"], check=True)

        def log(name):
            path = session.home / name
            return path.read_text().splitlines() if path.exists() else []

        def windows(workspace=None):
            return sorted((c["class"], c["workspace"]["id"]) for c in session.hjson("clients") or []
                          if workspace in (None, c["workspace"]["id"]))

        def front():
            return session.hjson("activeworkspace")["id"]

        def close(name):
            address = next(c["address"] for c in session.hjson("clients") if c["class"] == name)
            session.hyprctl("dispatch", f'hl.dsp.window.close({{ window = "address:{address}" }})')
            H.wait_for(lambda: name not in [c for c, _ in windows()], f"{name} cerrada")

        def finished():
            """The helper waits for its windows and leaves nothing running."""
            H.wait_for(lambda: subprocess.run(["pgrep", "-f", f"^{NATIVE} cortetsu-project"], capture_output=True).returncode == 1, "el fin del ayudante", timeout=30)

        def ask(method, *args):
            result = session.ipc("projecttest", method, *args)
            assert result.returncode == 0, result.stderr
            return result.stdout

        try:
            session.start(outputs=3)
            first, second = session.headless()[:2]
            # Off: the editor alone, where you are, and the helper is not called.
            session.focus_monitor(first)
            base = front()
            ask("open", str(work / "api"))
            H.wait_for(lambda: windows() == [("Code", base)], "solo el editor")
            assert not log("helper.log"), log("helper.log")

            # On: that window is already the project's, so its terminal goes beside it.
            session.focus_monitor(second)
            other = front()
            assert other != base
            ask("space", "terminal")
            ask("open", str(work / "api"))
            H.wait_for(lambda: windows() == [("Code", base), ("kitty", base)], "la terminal junto al editor abierto a mano")
            finished()
            assert front() == base and log("editor.log") == [str(work / "api")], (front(), log("editor.log"))

            # A new one, from a busy workspace: a free one of the same output.
            ask("space", "terminal,browser")

            # What it would do, asked first: nothing opens, and it is what then happens.
            def plan(name, editor="code"):
                request = {"path": str(work / name), "editor": str(session.home / "editor" / editor), "terminal": ["kitty"], "browser": True}
                done = subprocess.run([NATIVE, "cortetsu-project", "plan", json.dumps(request)], env=session.env(), capture_output=True, text=True, check=True)
                answer = json.loads(done.stdout)
                return {part["id"]: part["state"] for part in answer["parts"]}, answer["workspace"]
            before = windows()
            intended, where = plan("tienda")
            assert intended == {"editor": "launch", "terminal": "launch", "browser": "launch"}, intended
            assert plan("api")[0]["editor"] == "open" and plan("api")[1] == base, plan("api")
            assert plan("tienda", "falta")[0]["editor"] == "missing", plan("tienda", "falta")
            # A program that left after the last look: `open` refuses it by itself.
            request = {"path": str(work / "lento"), "editor": str(session.home / "editor/falta"), "terminal": ["kitty"], "browser": False, "accepted": []}
            refused = subprocess.run([NATIVE, "cortetsu-project", "open", json.dumps(request)], env=session.env(), capture_output=True, text=True, timeout=20)
            assert refused.returncode != 0 and "falta un programa: editor" in refused.stderr, refused
            assert windows() == before and front() == base, windows()

            # The editor is not installed: it is said, and nothing opens without a second Enter.
            ask("choose", str(work / "lento"), "falta")
            H.wait_for(lambda: "Falta el editor" in ask("said", str(work / "lento")), "lo que falta")
            assert json.loads(ask("said", str(work / "lento")))[0] is True and windows() == before, windows()
            ask("space", "terminal")
            ask("choose", str(work / "lento"), "falta")
            H.wait_for(lambda: len(windows()) == 3, "lo demás, al confirmarlo")
            finished()
            assert json.loads(ask("said", str(work / "lento")))[0] is False
            lone = next(c["address"] for c in session.hjson("clients") if c["class"] == "kitty" and c["workspace"]["id"] != base)
            session.hyprctl("dispatch", f'hl.dsp.window.close({{ window = "address:{lone}" }})')
            H.wait_for(lambda: windows() == before, "la terminal suelta cerrada")
            session.focus_monitor(first)
            ask("space", "terminal,browser")
            ask("open", str(work / "tienda"))
            H.wait_for(lambda: len(windows()) == 5, "las tres ventanas")
            finished()
            place = front()
            assert place == where, (place, where)
            assert place not in (base, other) and windows(place) == [("Code", place), ("kitty", place), ("navegador-web", place)], windows()
            assert session.focused_monitor() == first, session.focused_monitor()
            assert log("browser.log") == ["--new-window https://github.com/yo/tienda"], log("browser.log")
            terminal = next(c for c in session.hjson("clients") if c["class"] == "kitty" and c["workspace"]["id"] == place)
            assert Path(f"/proc/{terminal['pid']}/cwd").resolve() == (work / "tienda").resolve()

            # Again, from the other output: back to them, nothing twice.
            session.focus_monitor(second)
            ask("open", str(work / "tienda"))
            H.wait_for(lambda: front() == place, "la vuelta al proyecto")
            finished()
            assert len(windows()) == 5, windows()
            # What was closed comes back to the same place, alone.
            close("navegador-web")
            session.focus_monitor(second)
            ask("open", str(work / "tienda"))
            H.wait_for(lambda: ("navegador-web", place) in windows(), "el navegador de vuelta")
            finished()
            assert len(windows()) == 5 and front() == place, windows()

            # Its user goes elsewhere before a slow editor opens: it still goes with the rest.
            (session.home / "editor.delay").write_text("2.5")
            session.focus_monitor(second)
            ask("space", "terminal")
            ask("open", str(work / "lento"))
            H.wait_for(lambda: len(windows()) == 6, "la terminal del lento")
            space = next(c["workspace"]["id"] for c in session.hjson("clients")
                         if c["class"] == "kitty" and Path(f"/proc/{c['pid']}/cwd").resolve() == (work / "lento").resolve())
            session.focus_monitor(first)
            away = front()
            assert away != space
            H.wait_for(lambda: windows(space) == [("Code", space), ("kitty", space)], "el editor lento en su sitio")
            finished()
            assert front() == away, "opening does not take anyone from where they went"

            # Another one is asked for while a slow one opens: it waits its turn and opens too.
            ask("open", str(work / "uno"))
            time.sleep(0.6)
            ask("open", str(work / "dos"))
            H.wait_for(lambda: {str(work / "uno"), str(work / "dos")} <= set(log("editor.log")), "los dos editores", timeout=30)
            finished()
            ends = [c["workspace"]["id"] for c in session.hjson("clients")
                    if c["class"] == "kitty" and Path(f"/proc/{c['pid']}/cwd").resolve().name in ("uno", "dos")]
            assert len(set(ends)) == 2 and all(windows(id) == [("Code", id), ("kitty", id)] for id in ends), windows()

            # The output of that project is unplugged: its windows are still one press away.
            session.focus_monitor(first)
            session.hyprctl("output", "remove", second)
            H.wait_for(lambda: second not in session.headless(), "una salida menos")
            count = len(windows())
            ask("open", str(work / "lento"))
            H.wait_for(lambda: session.hjson("activewindow").get("workspace", {}).get("id") == space, "el proyecto en la salida que queda")
            finished()
            assert len(windows()) == count, windows()

            # tmux: asking does not start it.
            def sessions():
                state = json.loads(ask("sessions"))
                return state["rows"] if state["status"] == "ready" else None
            ask("ask", "")
            assert H.wait_for(lambda: sessions() is not None, "la respuesta") and sessions() == []
            env = session.env()
            assert subprocess.run(["tmux", "list-sessions"], env=env, capture_output=True).returncode == 1, "a server is running"
            for name in ("suelta", "trabajo"):
                subprocess.run(["tmux", "new-session", "-d", "-s", name, "-c", str(work / "api")], env=env, check=True)
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{away}" }})')
            shown = subprocess.Popen(["kitty", "--config", "NONE", "-o", "confirm_os_window_close=0", "--class", "mi-tmux", "tmux", "attach-session", "-t", "trabajo"],
                                     env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            session.extra_clients.append(shown)
            H.wait_for(lambda: "mi-tmux" in [c for c, _ in windows()], "la terminal de tmux")
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{base}" }})')
            H.wait_for(lambda: session.hjson("activewindow").get("class") != "mi-tmux", "otra ventana delante")
            time.sleep(0.5)
            ask("leave")
            ask("ask", "trab")
            H.wait_for(lambda: sessions() and "ir a su terminal" in sessions()[0][1], "la sesión y su ventana")
            assert [row[0] for row in sessions()] == ["trabajo"], sessions()
            ask("go", "0")
            H.wait_for(lambda: session.hjson("activewindow").get("class") == "mi-tmux", "la terminal que ya la tiene")
            before = len(windows())
            ask("ask", "suelta")
            ask("go", "0")
            H.wait_for(lambda: len(windows()) == before + 1, "una terminal nueva")
            H.wait_for(lambda: subprocess.run(["tmux", "list-clients", "-F", "#{session_name}"], env=env, text=True, capture_output=True).stdout.split().count("suelta") == 1, "la suelta, enganchada")
            assert (session.home / f"tmux-{os.getuid()}/default").is_socket()
            subprocess.run(["tmux", "kill-server"], env=env)
        finally:
            session.stop()
    print("PASS: cada proyecto abre sus ventanas juntas, vuelve a ellas y tmux lleva a su terminal")
    return 0


if __name__ == "__main__":
    sys.exit(main())
