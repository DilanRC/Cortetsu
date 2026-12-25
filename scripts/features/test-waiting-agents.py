#!/usr/bin/env python3
"""«Te espera»: the hooks of Claude Code and Codex, their files and the Hub's list.

    python3 scripts/features/test-waiting-agents.py NATIVE_DIR

NATIVE_DIR holds the built cortetsu-desktop-runtime (dist/native). Everything
runs with a temporary home. The command that `connect` writes is run as each
program runs it (sh -c, the event on standard input), and the configuration of
each one must come back byte by byte. Then the real WaitingAgents.qml and its
group of Settings, offscreen. The way to the window is test-waiting-agents-nested.py.
"""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
SESSION = "00893aaf-19fa-41d2-8238-13269b9b3ca0"
SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "modules/settings/sections"

ShellRoot {
    IpcHandler {
        target: "waiting"
        function summary(): string { return JSON.stringify(WaitingAgents.summary); }
        function preference(): string { return JSON.stringify(Array.from(CortetsuConfig.waitingAgents)); }
        function go(): void { WaitingAgents.go(); }
        function open(on: bool): void { page.active = on; }
        // Two presses, as in Settings: the first one arms it.
        function press(agent: string): string {
            const row = page.find(page.item, `waitingAgent-${agent}`);
            row.request();
            const armed = row.armed;
            row.request();
            return JSON.stringify([armed, row.actionLabel]);
        }
        function rows(): string {
            return JSON.stringify(["claude", "codex"].map(id => {
                const row = page.find(page.item, `waitingAgent-${id}`);
                const preview = page.find(page.item, `waitingPreview-${id}`);
                return row && [row.actionLabel, row.status, preview.visible, preview.detail, row.statusText];
            }));
        }
    }
    FloatingWindow {
        visible: true
        implicitWidth: 700
        implicitHeight: 700
        Loader {
            id: page
            active: false
            width: 700
            sourceComponent: WaitingAgentsGroup {}
            function find(item, name) {
                if (item?.objectName === name) return item;
                for (const child of item?.children ?? []) {
                    const hit = find(child, name);
                    if (hit) return hit;
                }
                return null;
            }
        }
    }
}
"""


class Home:
    def __init__(self, base, native):
        self.base, self.path, self.run_dir = base, base / "home", base / "run"
        self.bin = self.path / ".local/bin"
        self.bin.mkdir(parents=True)
        self.run_dir.mkdir(mode=0o700)
        tools = base / "tools"
        tools.mkdir()
        self.script(self.bin / "cortetsu-waiting", f'exec "{native}/cortetsu-desktop-runtime" cortetsu-waiting "$@"')
        self.clients([], "")
        self.script(tools / "hyprctl", f'cat "{base}/$2.json"')
        for agent in ("claude", "codex"):
            self.script(tools / agent, "exit 0")
        self.env = {"HOME": str(self.path), "PATH": f"{tools}:{self.bin}:/usr/bin", "XDG_RUNTIME_DIR": str(self.run_dir), "LANG": "C.UTF-8"}
        self.files = {"claude": self.path / ".claude/settings.json", "codex": self.path / ".codex/hooks.json"}
        self.folder = self.run_dir / "cortetsu/waiting"

    @staticmethod
    def script(path, body):
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(0o755)

    def clients(self, clients, active, pid=None):
        (self.base / "clients.json").write_text(json.dumps(clients))
        (self.base / "activewindow.json").write_text(json.dumps({"address": active, "pid": pid} if active else {}))

    def helper(self, *args, ok=True):
        run = subprocess.run(["cortetsu-waiting", *args], env=self.env, text=True, capture_output=True, timeout=20)
        assert (run.returncode == 0) == ok, (args, run)
        return run

    def list(self):
        return json.loads(self.helper("list").stdout)

    def commands(self, agent):
        """Event → the commands of ours, as the program reads them."""
        hooks = json.loads(self.files[agent].read_text())["hooks"]
        return {event: [handler for group in groups for handler in group["hooks"] if "cortetsu-waiting" in handler["command"]]
                for event, groups in hooks.items()}

    def event(self, agent, name, session=SESSION, command=None, **more):
        """What the program does: sh -c, its JSON, and nothing may come back."""
        command = command or self.commands(agent)[name][0]["command"]
        data = more.pop("raw", None) or json.dumps({"session_id": session, "hook_event_name": name, "cwd": "/x/Mi proyecto", **more})
        run = subprocess.run(["sh", "-c", command], env=self.env, input=data, text=True, capture_output=True, timeout=20)
        assert (run.returncode, run.stdout, run.stderr) == (0, "", ""), run


def configuration(home):
    mine = b'{\n    "model":"opus", "hooks" : {"Stop":[ {"hooks":[{"type":"command","command":"nota.py"}]} ]},\n  "z": 1.0, "a": "\\u00e1"}'
    for agent, file in home.files.items():
        file.parent.mkdir(parents=True)
        # A link to where its owner keeps it, with its own permissions.
        kept = home.path / f"dotfiles-{agent}.json"
        kept.write_bytes(mine)
        kept.chmod(0o640)
        file.symlink_to(kept)
        home.helper("connect", agent)
        state = {row["id"]: row for row in json.loads(home.helper("status").stdout)}[agent]
        assert state["connected"] and state["installed"] and not state["error"], state
        after = json.loads(file.read_text())
        assert after["model"] == "opus" and after["hooks"]["Stop"][0]["hooks"][0]["command"] == "nota.py"
        commands = home.commands(agent)
        assert set(commands) == set(state["events"]), commands
        assert all(len(ours) == 1 and ours[0]["command"] == state["command"] for ours in commands.values()), commands
        # What runs at every step of the agent never makes it wait.
        assert commands["PostToolUse"][0]["async"] is True
        once = file.read_bytes()
        home.helper("connect", agent)
        assert file.read_bytes() == once, "twice is once"
        home.helper("disconnect", agent)
        assert file.is_symlink() and kept.read_bytes() == mine and kept.stat().st_mode & 0o777 == 0o640
        home.helper("disconnect", agent)
        assert kept.read_bytes() == mine

        # Changed since by its program: only ours goes.
        home.helper("connect", agent)
        changed = json.loads(file.read_text())
        changed["model"] = "otro"
        file.write_text(json.dumps(changed))
        home.helper("disconnect", agent)
        assert json.loads(file.read_text()) == {**json.loads(mine), "model": "otro"}

        # What cannot be read is not touched, and it is said.
        for broken in (b'{"hooks": ', b'[]', b'{"hooks": {"Stop": 3}}', b'// nota\n{}'):
            kept.write_bytes(broken)
            assert home.helper("connect", agent, ok=False).stderr.strip()
            assert kept.read_bytes() == broken
        # A link that leads nowhere is not a missing file.
        kept.unlink()
        assert "enlace" in home.helper("connect", agent, ok=False).stderr
        home.helper("disconnect", agent, ok=False)
        assert file.is_symlink() and not kept.exists()
        assert "enlace" in {row["id"]: row for row in json.loads(home.helper("status").stdout)}[agent]["error"]
        file.unlink()

        # Without a file before, none after.
        home.helper("connect", agent)
        assert file.is_file()
        home.helper("disconnect", agent)
        assert not file.exists() and file.parent.is_dir()
    assert not list((home.path / ".local/state/cortetsu/waiting").iterdir()), "no copy is left behind"
    home.helper("connect", "otro", ok=False)


def sessions(home):
    me = os.getpid()
    for agent in home.files:
        home.helper("connect", agent)
    home.clients([{"pid": me, "address": "0xa", "focusHistoryID": 1}], "0xb")
    home.event("claude", "Notification", notification_type="permission_prompt", message="SECRETO")
    home.event("codex", "Stop", session="otra", last_assistant_message="SECRETO", background_tasks=[], session_crons=[])
    waiting = home.list()
    assert [(w["agent"], w["kind"], w["project"], w["window"], w["pid"]) for w in waiting] == [
        ("Claude Code", "asks", "Mi proyecto", "0xa", me), ("Codex", "ended", "Mi proyecto", "0xa", me)], waiting
    assert home.folder.stat().st_mode & 0o077 == 0 or home.run_dir.stat().st_mode & 0o077 == 0
    for file in home.folder.iterdir():
        assert "SECRETO" not in file.read_text() and file.stat().st_mode & 0o777 == 0o600
    # Its user answered: it goes on.
    home.event("claude", "UserPromptSubmit", prompt="SECRETO")
    assert [w["agent"] for w in home.list()] == ["Codex"]
    home.helper("seen", home.list()[0]["id"])
    assert home.list() == []
    for wrong in ("../../x", "claude.../x", "otro.a"):
        home.helper("seen", wrong, ok=False)

    # It goes on alone, or it is in front: nobody is waited for.
    home.event("claude", "Stop", background_tasks=[{"type": "subagent"}])
    home.clients([{"pid": me, "address": "0xa", "focusHistoryID": 0}], "0xa")
    home.event("claude", "Notification")
    home.event("claude", "Stop")
    assert home.list() == []

    # Two windows of one program: the session is in the one where it was written to.
    windows = [{"pid": me, "address": "0xa", "focusHistoryID": 1}, {"pid": me, "address": "0xb", "focusHistoryID": 0}]
    home.clients(windows, "0xa", me)
    home.event("claude", "UserPromptSubmit")
    home.clients(windows, "0xb", me)
    home.event("claude", "PostToolUse")
    home.event("claude", "Notification")
    assert [w["window"] for w in home.list()] == ["0xa"]
    # A subagent that goes on does not answer for the one that asks.
    home.event("claude", "PostToolUse", agent_id="x")
    assert len(home.list()) == 1
    home.event("claude", "SessionEnd")
    assert home.list() == [] and not list((home.run_dir / "cortetsu/waiting-windows").iterdir())

    # Nothing it is given disturbs the program.
    for raw in ("", "no es JSON", "[]", '{"session_id": "../../x", "hook_event_name": "Stop"}', '{"hook_event_name": "Stop"}'):
        home.event("claude", "Stop", raw=raw)
    assert home.list() == [] and not list(home.run_dir.glob("*.json"))

    # Killed: nobody waits there any more.
    home.clients([], "")
    command = home.commands("claude")["Stop"][0]["command"]
    subprocess.run([sys.executable, "-c", "import subprocess, sys; subprocess.run(['sh', '-c', sys.argv[1]], input=sys.argv[2].encode(), check=True)",
                    command, json.dumps({"session_id": "muerta", "hook_event_name": "Stop", "cwd": "/x"})], env=home.env, check=True)
    assert len(list(home.folder.iterdir())) == 1
    assert home.list() == [] and not list(home.folder.iterdir())

    # Cortetsu gone, the hooks that stayed do nothing.
    helper = home.bin / "cortetsu-waiting"
    helper.rename(home.bin / "otro")
    home.event("claude", "Stop", command=command)
    (home.bin / "otro").rename(helper)
    for agent in home.files:
        home.helper("disconnect", agent)


def shell(home):
    tree = home.base / "shell"
    for name in ("modules", "components", "services", "theme", "assets", "utils", "data"):
        shutil.copytree(ROOT / name, tree / name)
    (tree / "shell.qml").write_text(SHELL)
    preferences = home.path / ".config/cortetsu/preferences.json"
    preferences.parent.mkdir(parents=True)
    preferences.write_text(json.dumps({"schema": 1}))
    log = home.base / "qs.log"
    env = {**home.env, "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1", "DBUS_SESSION_BUS_ADDRESS": f"unix:path={home.base}/none"}
    process = subprocess.Popen(["quickshell", "-p", str(tree / "shell.qml"), "--no-color"], env=env,
                               stdout=log.open("w"), stderr=subprocess.STDOUT, start_new_session=True)

    def ask(*args):
        run = subprocess.run(["quickshell", "ipc", "-p", str(tree / "shell.qml"), "call", "waiting", *args],
                             env=env, text=True, capture_output=True, timeout=10)
        assert run.returncode == 0, run
        return json.loads(run.stdout) if run.stdout.strip() else None

    def wait(ready, what):
        end = time.monotonic() + 12
        while time.monotonic() < end:
            if (value := ready()):
                return value
            time.sleep(0.05)
        raise AssertionError(f"{what} did not come\n{log.read_text()[-3000:]}")

    try:
        wait(lambda: "Configuration Loaded" in log.read_text(), "the shell")
        # Off: not even the folder.
        time.sleep(1)
        assert ask("summary") is None and not home.folder.exists()
        ask("open", "true")
        rows = wait(lambda: (r := ask("rows")) and all(r) and r, "the agents")
        assert [row[:3] for row in rows] == [["Conectar", "", True]] * 2, rows
        command = json.loads(home.helper("status").stdout)[0]["command"]
        assert command in rows[0][3] and "PostToolUse" in rows[0][3] and "/hooks" in rows[1][3], rows
        assert not home.files["claude"].exists(), "looking changes nothing"
        assert ask("press", "claude") == [True, "Conectar"]
        wait(lambda: ask("rows")[0][:3] == ["Desconectar", "", False], "the connection")
        assert ask("preference") == ["claude"]
        ask("open", "false")
        wait(home.folder.is_dir, "the watched folder")
        time.sleep(0.5)

        home.event("claude", "Notification")
        first = wait(lambda: ask("summary"), "the one that waits")
        assert first["asks"] and first["label"] == "Mi proyecto" and first["tooltip"].startswith("Claude Code necesita tu respuesta · Mi proyecto · "), first
        home.event("claude", "Stop", session="b", cwd="/x/otro")
        both = wait(lambda: (s := ask("summary")) and "2" in s["label"] and s, "both")
        assert both["asks"] and "Claude Code ha terminado · otro" in both["tooltip"], both
        home.event("claude", "PostToolUse")
        left = wait(lambda: (s := ask("summary")) and s["label"] == "otro" and s, "the one left")
        assert not left["asks"]
        # Without a window (tmux) there is nowhere to go, and it still waits.
        assert "Pulsa" not in left["tooltip"]
        ask("go")
        time.sleep(0.4)
        assert ask("summary") and len(list(home.folder.iterdir())) == 1
        home.event("claude", "UserPromptSubmit", session="b")
        wait(lambda: ask("summary") is None and not list(home.folder.iterdir()), "nobody")

        # A configuration that broke meanwhile is told and not touched.
        good = home.files["claude"].read_bytes()
        ask("open", "true")
        wait(lambda: ask("rows")[0], "the page")
        home.files["claude"].write_text("{")
        ask("press", "claude")
        wait(lambda: ask("rows")[0][1] == "error" and "JSON" in ask("rows")[0][4], "the failure")
        assert home.files["claude"].read_text() == "{"
        home.files["claude"].write_bytes(good)
        home.event("claude", "Notification")
        wait(lambda: ask("summary"), "the one that waits")
        ask("press", "claude")
        wait(lambda: ask("preference") == [], "off again")
        assert ask("summary") is None and not home.files["claude"].exists()
        text = log.read_text()
        for bad in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
            assert bad not in text, text[-3000:]
    finally:
        process.send_signal(signal.SIGTERM)
        process.wait(timeout=10)


def main():
    if len(sys.argv) < 2 or not (Path(sys.argv[1]) / "cortetsu-desktop-runtime").is_file():
        sys.exit(__doc__)
    native = Path(sys.argv[1]).resolve()
    with tempfile.TemporaryDirectory(prefix="waiting-", ignore_cleanup_errors=True) as tmp:
        for part in (configuration, sessions, shell):
            base = Path(tmp) / part.__name__
            base.mkdir()
            part(Home(base, native))
    print("PASS: the hooks tell who waits and nothing else, and each configuration comes back byte by byte")


if __name__ == "__main__":
    main()
