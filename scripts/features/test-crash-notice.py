#!/usr/bin/env python3
"""A program that closes by itself is told once, with its trace at hand.

The real watcher (CrashWatch.qml, through the Loader of shell.qml), the real
notification server and the real `cortetsu-crash` run in Quickshell on a private
bus and a temporary home. Doubles: the dump folder, the journal, the terminal and
the agent. Needs dist/native (scripts/build-native.sh).
"""
import json
import os
import pty
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
BOOT = "1994417c29a44093acb3cb132910bb53"
LOADER = re.search(r"    Loader \{\n        active: CortetsuConfig\.crashNotice\n.*?\n    \}\n", (ROOT / "shell.qml").read_text(), re.S).group()
SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"

ShellRoot {
    id: root
    property var told: []
    readonly property var list: Notifs.list
    // What arrives is printed, and the button named in PRESS is pressed.
    onListChanged: root.list.filter(item => !root.told.includes(item)).forEach(item => {
        root.told.push(item);
        Qt.callLater(() => {
            console.log("TOLD " + JSON.stringify({ title: item.summary, body: item.body, actions: item.actions.map(action => action.text) }));
            item.actions.find(action => action.text === Quickshell.env("PRESS"))?.invoke();
        });
    })
""" + LOADER + "}\n"
JOURNAL = """#!/usr/bin/python3
import os, sys
from pathlib import Path
base = Path(os.environ["DOUBLES"])
with open(base / "journal.log", "a") as log: log.write("x")
want = {a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("COREDUMP_PID=")}
entry = base / ("entry-" + want.pop() + ".json")
if entry.exists(): print(entry.read_text())
"""
RECORD = "#!/bin/sh\nprintf '%s\\n' \"$@\" >> \"$DOUBLES/{}.log\"\n"
# The notice runs apart from the shell; anything else would be a terminal.
LAUNCH = RECORD.format("terminal").replace("\n", "\ncase \"$*\" in *" + '" cortetsu-crash notice") shift 3; exec "$@";; esac\n', 1)
PACMAN = "#!/bin/sh\necho \"$3 is owned by faro 2.1-1\"\n"


class Bench:
    def __init__(self, base, enabled=True, press=""):
        self.base, self.dumps, self.home = base, base / "dumps", base / "home"
        self.log = base / "qs.log"
        for folder in (self.dumps, base / "bin", base / "run", self.home / ".config/cortetsu"):
            folder.mkdir(parents=True)
        (base / "run").chmod(0o700)
        shell = base / "shell"
        for name in ("modules", "components", "services", "theme", "assets", "utils"):
            shutil.copytree(ROOT / name, shell / name)
        (shell / "shell.qml").write_text(SHELL)
        for name, text in (("journalctl", JOURNAL), ("pacman", PACMAN), ("claude", RECORD.format("agent")),
                           ("cortetsu-launch-persistent", LAUNCH)):
            (base / "bin" / name).write_text(text)
            (base / "bin" / name).chmod(0o755)
        (base / "bin/cortetsu-crash").symlink_to(ROOT / "bin/cortetsu-crash")
        (self.home / ".config/cortetsu/preferences.json").write_text(json.dumps({"schema": 1, "crashNotice": enabled}))
        self.env = {**os.environ, "HOME": str(self.home), "XDG_CONFIG_HOME": str(self.home / ".config"), "XDG_STATE_HOME": str(self.home / ".local/state"),
                    "XDG_CACHE_HOME": str(self.home / ".cache"), "XDG_RUNTIME_DIR": str(base / "run"), "QT_QPA_PLATFORM": "offscreen",
                    "PATH": f"{base / 'bin'}:/usr/bin", "DOUBLES": str(base), "PRESS": press, "CORTETSU_COREDUMP_DIR": str(self.dumps),
                    "CORTETSU_REPO_ROOT": str(REPO), "LANG": "C.UTF-8"}
        for name in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
            self.env.pop(name, None)
        self.bus = self.shell = None

    def __enter__(self):
        # Without service folders: the portals of the real session stay out.
        config = self.base / "bus.conf"
        config.write_text(f'<busconfig><type>session</type><listen>unix:dir={self.base / "run"}</listen><policy context="default">'
                          '<allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>')
        self.bus = subprocess.Popen(["dbus-daemon", f"--config-file={config}", "--nofork", "--print-address=1"], env=self.env, stdout=subprocess.PIPE, text=True)
        self.env["DBUS_SESSION_BUS_ADDRESS"] = self.bus.stdout.readline().strip()
        return self

    def start(self):
        self.shell = subprocess.Popen(["quickshell", "-p", str(self.base / "shell/shell.qml"), "--no-color"], env=self.env,
                                      stdout=self.log.open("a"), stderr=subprocess.STDOUT, start_new_session=True)
        self.wait(lambda: "Configuration Loaded" in self.log.read_text(), "the shell")
        time.sleep(1.2)

    def __exit__(self, *_):
        for process in (self.shell, self.bus):
            if process:
                process.send_signal(signal.SIGTERM)
                process.wait(timeout=10)

    def wait(self, ready, what, seconds=12):
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            if ready():
                return
            time.sleep(0.05)
        raise AssertionError(f"{what} did not come\n{self.log.read_text()[-3000:]}")

    def fall(self, comm, pid, sign="SIGSEGV", uid=None, entry=True, ago=0):
        at = int((time.time() - ago) * 1_000_000)
        if entry:
            (self.base / f"entry-{pid}.json").write_text(json.dumps({
                "COREDUMP_EXE": f"/usr/bin/{comm}", "COREDUMP_SIGNAL_NAME": sign, "COREDUMP_CMDLINE": "faro --token=SECRETO",
                "MESSAGE": f"Process {pid} ({comm}) of user 1000 dumped core.\n\nStack trace of thread {pid}:\n#0  0x1 romper\x1b[31m (faro + 0x2)"}))
        name = f"core.{comm}.{os.getuid() if uid is None else uid}.{BOOT}.{pid}.{at}.zst"
        # As systemd does: it appears whole, under its name.
        hidden = self.dumps / f".#{name}"
        hidden.write_text("x")
        os.utime(hidden, (at / 1e6, at / 1e6))
        hidden.rename(self.dumps / name)
        return f"{at}-{pid}"

    def told(self):
        return [json.loads(line.split("TOLD ", 1)[1]) for line in self.log.read_text().splitlines() if "TOLD " in line]

    def read(self, name):
        path = self.base / f"{name}.log"
        return path.read_text().splitlines() if path.exists() else []

    def report(self, identifier):
        return self.home / ".local/state/cortetsu/crashes" / f"{identifier}.txt"


def commands(bench):
    """The command lines of this bench's processes."""
    for entry in Path("/proc").glob("[0-9]*"):
        try:
            if f"DOUBLES={bench.base}\0".encode() in (entry / "environ").read_bytes():
                yield (entry / "cmdline").read_bytes().decode(errors="replace")
        except OSError:
            continue


def told_once(bench):
    old = bench.fall("viejo", 10, ago=600)
    fresh = bench.fall("shell", 11, ago=20)
    bench.start()
    bench.wait(lambda: len(bench.told()) == 1, "what fell just before the shell came back")
    assert bench.told()[0]["title"].startswith("shell ") and not bench.report(old).exists() and bench.report(fresh).exists()
    started = time.monotonic()
    first = bench.fall("faro.app", 20)
    bench.wait(lambda: len(bench.told()) == 2, "the notice")
    assert time.monotonic() - started < 5
    assert bench.told()[1] == {"title": "faro.app se cerró de forma inesperada", "body": "Usó memoria que no era suya", "actions": ["Ver traza", "Diagnosticar"]}, bench.told()
    # Pressed by the shell itself: the button opens the terminal, nothing else.
    bench.wait(lambda: bench.read("terminal")[-3:] == ["cortetsu-crash", "trace", first], "the terminal")
    assert not bench.read("agent")
    text = bench.report(first).read_text()
    assert "romper[31m" in text and "Paquete: faro 2.1-1" in text and "SECRETO" not in text and "\x1b" not in text, text
    assert bench.report(first).stat().st_mode & 0o777 == 0o600 and bench.report(first).parent.stat().st_mode & 0o777 == 0o700
    # Two at once: the slow one does not hold the other.
    bench.fall("lento", 18, entry=False), bench.fall("rapido", 19)
    started = time.monotonic()
    bench.wait(lambda: any("rapido" in one["title"] for one in bench.told()), "the quick one")
    assert time.monotonic() - started < 2.5
    bench.wait(lambda: any("lento" in one["title"] for one in bench.told()), "the slow one")
    before = len(bench.told())
    # Again and again: kept, not told. Someone else's and a Ctrl+\\ are neither.
    again = [bench.fall("faro.app", pid) for pid in (21, 22, 23)]
    bench.wait(lambda: all(bench.report(one).exists() and "Señal" in bench.report(one).read_text() for one in again), "their traces")
    other, quit_ = bench.fall("ajeno", 30, uid=os.getuid() + 1), bench.fall("cerrado", 31, sign="SIGQUIT")
    late = bench.fall("tarde", 40, entry=False)
    bench.wait(lambda: len(bench.told()) == before + 1, "a notice without its trace")
    assert bench.told()[-1]["title"].startswith("tarde ") and "no ha escrito la traza" in bench.report(late).read_text(), bench.told()
    assert not bench.report(other).exists() and not bench.report(quit_).exists()
    # At rest, nothing asks.
    (bench.base / "entry-18.json").write_text((bench.base / "entry-19.json").read_text())
    (bench.base / "entry-40.json").write_text(json.dumps({"COREDUMP_EXE": "/usr/bin/tarde", "COREDUMP_SIGNAL_NAME": "SIGABRT", "MESSAGE": "x\ny"}))
    bench.wait(lambda: "SIGABRT" in bench.report(late).read_text(), "the late trace")
    bench.wait(lambda: not any("cortetsu-crash" in words for words in commands(bench)), "the end of the helpers")
    asked = bench.read("journal")
    time.sleep(2.5)
    assert bench.read("journal") == asked and len(bench.told()) == before + 1
    for word in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
        assert word not in bench.log.read_text(), bench.log.read_text()[-3000:]


def answer(bench, identifier, text):
    pid, fd = pty.fork()
    if pid == 0:
        os.execvpe("cortetsu-crash", ["cortetsu-crash", "diagnose", identifier], bench.env)
    said = b""
    while b"no enviar nada: " not in said:
        said += os.read(fd, 65536)
    assert not bench.read("agent"), "asked before anything is sent"
    os.write(fd, text)
    try:
        while os.read(fd, 65536):
            pass
    except OSError:
        pass
    os.waitpid(pid, 0)
    os.close(fd)
    return said.decode()


def agent_only_on_a_yes(bench):
    bench.start()
    one = bench.fall("faro", 50)
    bench.wait(lambda: bench.read("terminal"), "the terminal")
    assert bench.read("terminal")[-3:] == ["cortetsu-crash", "diagnose", one]
    assert "romper" in answer(bench, one, b"\n") and not bench.read("agent")
    answer(bench, one, b"7\n")
    assert not bench.read("agent")
    answer(bench, one, b"1\n")
    assert any("romper" in line for line in bench.read("agent")), bench.read("agent")
    gone = subprocess.run(["cortetsu-crash", "trace", "../../x"], env=bench.env, capture_output=True, text=True)
    assert gone.returncode and "ya no está" in gone.stderr, gone


def off_is_nothing(bench):
    one = bench.fall("faro", 60)
    bench.start()
    bench.fall("faro", 61)
    time.sleep(2)
    assert not bench.told() and not bench.read("journal") and not bench.report(one).parent.exists()


CASES = {"once": (told_once, {"press": "Ver traza"}), "agent": (agent_only_on_a_yes, {"press": "Diagnosticar"}), "off": (off_is_nothing, {"enabled": False})}

if __name__ == "__main__":
    wanted = sys.argv[1:] or list(CASES)
    for name in wanted:
        case, options = CASES[name]
        with tempfile.TemporaryDirectory(prefix="ccr", dir="/tmp") as folder, Bench(Path(folder), **options) as bench:
            case(bench)
    print(f"PASS: {len(wanted)} cases: a program that closes by itself is told once, and off it is nothing")
