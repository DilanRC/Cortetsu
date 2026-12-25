#!/usr/bin/env python3
"""A long terminal command tells its end; a short one, or with the preference off, nothing.

The real hook (data/long-jobs.fish) runs in an interactive fish with a temporary
home: what is read is what it sends to the terminal. The real LongJobs.qml, through
the Loader of shell.qml, puts the link in and takes it out. The terminal's part
(focus, coming back to the tab) is test-long-jobs-nested.py. Needs fish.
"""
import json
import os
import re
import shutil
import signal
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
HOOK = ROOT / "data/long-jobs.fish"
LOADER = re.search(r"    Loader \{\n        active: CortetsuConfig\.longJobSeconds > 0\n.*?\n    \}\n", (ROOT / "shell.qml").read_text(), re.S).group()
SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"

ShellRoot {
    IpcHandler {
        target: "jobs"
        function seconds(value: int): void { CortetsuConfig.longJobSeconds = value; }
    }
""" + LOADER + "}\n"
NOTICE = re.compile(r"\x1b\]99;([^;]*);([^\x1b]*)\x1b\\")


def ended(home, *commands, seconds=30, term="xterm-kitty", hooks=False):
    """What the hook sends for each (milliseconds, exit code, command line)."""
    preferences = home / ".config/cortetsu/preferences.json"
    preferences.unlink(missing_ok=True)
    if seconds is not None:
        preferences.write_text(json.dumps({"schema": 1, "longJobSeconds": seconds, "hooks": hooks}, indent=2))
    script = [f"source {HOOK}", "cd ~/Mi\\ proyecto"]
    for index, (lasted, code, _) in enumerate(commands):
        script += [f"set -g CMD_DURATION {lasted}", f"command sh -c 'exit {code}'", f"emit fish_postexec $LINE{index}", "echo =END="]
    env = {"PATH": f"{home}/bin:{os.environ['PATH']}", "HOME": str(home), "TERM": term, "LANG": "C.UTF-8",
           **{f"LINE{index}": line for index, (_, _, line) in enumerate(commands)}}
    run = subprocess.run(["fish", "-i", "-c", "\n".join(script)], env=env, text=True, capture_output=True, timeout=20)
    assert run.returncode == 0 and not run.stderr, run.stderr
    answer = []
    for text in run.stdout.split("=END=")[:-1]:
        parts = NOTICE.findall(text)
        # Nothing but the notice: an escape that got out would be left here.
        assert "\x1b" not in NOTICE.sub("", text), repr(text)
        answer.append([body for _, body in parts])
        if parts:
            heads = [head for head, _ in parts]
            assert "o=unfocused" in heads[0] and "a=focus" in heads[0], heads
            assert [("d=0" in head) for head in heads] == [True, True, False], heads
            assert len({re.search(r"i=([\w-]+)", head).group(1) for head in heads}) == 1, heads
    return answer


def hook(home):
    (home / "Mi proyecto").mkdir()
    button = "Ir a la terminal"
    told = ended(home,
        (200_000, 0, "cargo build --token SECRETO"),
        (45_000, 2, "sudo -E -u otro ./scripts/hacer.sh SECRETO"),
        (7_300_000, 130, "CLAVE=SECRETO time sleep 9"),
        (31_000, 0, "ev\x1b]0;hola\x07il SECRETO"),
        (30_000, 0, 'CLAVE="uno SECRETO tres" OTRA=\'a \\\' SECRETO b\' env --x="p SECRETO q" make todo'),
        (30_000, 0, "CLAVE=(pass show SECRETO) psql"),
        (30_000, 0, 'env --unset "uno SECRETO tres" make'),
        (30_000, 0, "$(raro)"),
        (29_999, 0, "corta"), (50, 1, "ls"))
    assert told == [
        ["cargo terminó", "En 3 min 20 s · Mi proyecto", button],
        ["hacer.sh falló", "Código 2 tras 45 s · Mi proyecto", button],
        ["sleep se interrumpió", "Tras 2 h 1 min · Mi proyecto", button],
        ["Orden terminó", "En 31 s · Mi proyecto", button],
        ["make terminó", "En 30 s · Mi proyecto", button],
        *[["Orden terminó", "En 30 s · Mi proyecto", button]] * 3,
        [], []], told
    # The user's scripts of job.d: called only with their preference on.
    called = home / "called"
    (home / "bin").mkdir()
    (home / "bin/cortetsu-hook").write_text(f'#!/bin/sh\nprintf "%s|" "$@" > "{called}.new"\nmv "{called}.new" "{called}"\n')
    (home / "bin/cortetsu-hook").chmod(0o755)
    long = (900_000, 0, "cargo build")
    ended(home, long)
    ended(home, (900, 0, "ls"), hooks=True)
    time.sleep(0.5)
    assert not called.exists(), called.read_text()
    ended(home, (65_000, 3, "make SECRETO"), hooks=True)
    end = time.monotonic() + 5
    while not called.exists():
        assert time.monotonic() < end, "the scripts were not called"
        time.sleep(0.05)
    assert called.read_text() == f"run|job|name=make|seconds=65|code=3|folder={home}/Mi proyecto|", called.read_text()
    assert ended(home, long, seconds=0) == [[]], "off, a terminal that was open says nothing"
    assert ended(home, long, seconds=None) == [[]], "without preferences there is no notice"
    assert ended(home, long, seconds=1800) == [[]] and ended(home, long, seconds=300) != [[]]
    assert ended(home, long, term="xterm-256color") == [[]], "another terminal would show the escape or lose it"


class Bench:
    """LongJobs.qml in Quickshell, offscreen, with its own home."""

    def __init__(self, base, seconds):
        self.base, self.home, self.log = base, base / "home", base / "qs.log"
        self.link = self.home / ".local/share/fish/vendor_conf.d/cortetsu-long-jobs.fish"
        (self.home / ".config/cortetsu").mkdir(parents=True)
        (base / "run").mkdir(mode=0o700)
        self.shell = base / "shell"
        for name in ("modules", "components", "services", "theme", "assets", "utils", "data"):
            shutil.copytree(ROOT / name, self.shell / name)
        (self.shell / "shell.qml").write_text(SHELL)
        (self.home / ".config/cortetsu/preferences.json").write_text(json.dumps({"schema": 1, "longJobSeconds": seconds}))
        self.env = {"PATH": os.environ["PATH"], "LANG": "C.UTF-8", "HOME": str(self.home), "XDG_RUNTIME_DIR": str(base / "run"),
                    "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1",
                    "DBUS_SESSION_BUS_ADDRESS": f"unix:path={base}/none"}

    def __enter__(self):
        self.process = subprocess.Popen(["quickshell", "-p", str(self.shell / "shell.qml"), "--no-color"], env=self.env,
                                        stdout=self.log.open("w"), stderr=subprocess.STDOUT, start_new_session=True)
        self.wait(lambda: "Configuration Loaded" in self.log.read_text(), "the shell")
        return self

    def __exit__(self, *_):
        self.process.send_signal(signal.SIGTERM)
        self.process.wait(timeout=10)

    def wait(self, ready, what):
        end = time.monotonic() + 12
        while time.monotonic() < end:
            if ready():
                return
            time.sleep(0.05)
        raise AssertionError(f"{what} did not come\n{self.log.read_text()[-3000:]}")

    def seconds(self, value):
        subprocess.run(["quickshell", "ipc", "-p", str(self.shell / "shell.qml"), "call", "jobs", "seconds", str(value)],
                       env=self.env, check=True, capture_output=True, timeout=10)


def link(base):
    with Bench(base / "off", 0) as bench:
        time.sleep(1)
        assert not (bench.home / ".local/share/fish").exists(), "off, it leaves nothing"
        bench.seconds(30)
        bench.wait(bench.link.is_symlink, "the link")
        assert bench.link.resolve() == (bench.shell / "data/long-jobs.fish").resolve()
        # fish itself finds it there: this is how a new terminal gets the hook.
        found = subprocess.run(["fish", "-i", "-c", "functions -q __cortetsu_long_job"], timeout=20,
                               env={"PATH": os.environ["PATH"], "HOME": str(bench.home), "TERM": "xterm-kitty"})
        assert found.returncode == 0, "fish did not load the hook"
        bench.seconds(60)
        time.sleep(0.4)
        assert bench.link.is_symlink()
        bench.seconds(0)
        bench.wait(lambda: not bench.link.is_symlink(), "its removal")
    with Bench(base / "on", 30) as bench:
        bench.wait(bench.link.is_symlink, "the link")
    time.sleep(0.4)
    assert bench.link.is_symlink(), "closing the shell is not turning it off"
    # What somebody else wrote under that name is neither replaced nor removed.
    foreign = Bench(base / "foreign", 30)
    foreign.link.parent.mkdir(parents=True)
    foreign.link.write_text("# mío\n")
    with foreign as bench:
        time.sleep(1)
        bench.seconds(0)
        time.sleep(0.6)
    assert foreign.link.read_text() == "# mío\n"


def main():
    with tempfile.TemporaryDirectory(prefix="long-jobs-", ignore_cleanup_errors=True) as tmp:
        base = Path(tmp)
        (base / "fish/.config/cortetsu").mkdir(parents=True)
        hook(base / "fish")
        link(base)
    print("PASS: a long command tells how it ended and where, without its arguments; off, there is no link and nothing is said")


if __name__ == "__main__":
    main()
