#!/usr/bin/env python3
"""`cortetsu … --json`: the same report as the text, as JSON, and nothing invented for the rest."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[2]
PLATFORM = r'''#!/bin/sh
case "$1 $2" in
    "system status") printf 'System generations:\n  current=/g/2\n  current_revision=abc=def\n  previous=missing\n' ;;
    "dotfiles status") printf 'Dotfiles generations:\n  profile=personal\n  managed_targets=45/45\n' ;;
    "doctor "*) printf '{"args":"%s"}\n' "$*" ;;
    *) echo "unexpected: $*" >&2; exit 9 ;;
esac
'''
SYSTEMCTL = '#!/bin/sh\ncase "$*" in *--value) echo 42 ;; *) printf "MainPID=42\\nActiveState=active\\n" ;; esac\n'

with tempfile.TemporaryDirectory(prefix="cortetsu-cli-json-") as temporary:
    base = Path(temporary)
    repo, tools = base / "repo", base / "bin"
    (repo / "scripts").mkdir(parents=True)
    tools.mkdir()
    (repo / "cortetsu.toml").touch()
    shutil.copy(REPO / "scripts/cortetsu", repo / "scripts/cortetsu")
    for path, text in ((repo / "scripts/cortetsu-platform", PLATFORM), (tools / "systemctl", SYSTEMCTL),
                       (tools / "qs", '#!/bin/sh\necho "$@"\n')):
        path.write_text(text)
        path.chmod(0o755)
    env = {**os.environ, "HOME": str(base), "PATH": f"{tools}:{os.environ['PATH']}", "CORTETSU_REPO_ROOT": str(repo),
           "XDG_CONFIG_HOME": str(base / "cfg"), "XDG_DATA_HOME": str(base / "data"), "XDG_STATE_HOME": str(base / "state")}

    def call(*args):
        return subprocess.run([str(repo / "scripts/cortetsu"), *args], env=env, cwd=repo,
                              capture_output=True, text=True, timeout=20)

    def report(*args):
        done = call(*args)
        assert done.returncode == 0, (args, done.stderr)
        return json.loads(done.stdout)

    system = {"current": "/g/2", "current_revision": "abc=def", "previous": None}
    assert report("generations", "--json") == report("-j", "system", "status") == system
    assert report("dotfiles", "status", "-j") == {"profile": "personal", "managed_targets": "45/45"}
    status = report("status", "--json")
    assert status["system_generations"] == system
    assert status["shell_generations"]["current"] is None
    assert report("shell", "status", "-j") == {"MainPID": "42", "ActiveState": "active"}
    assert report("doctor", "--json")["args"].startswith("doctor ")
    assert list(report("version", "--json")) == ["version"]

    # A report that breaks halfway fails, as its text form does.
    platform = repo / "scripts/cortetsu-platform"
    platform.write_text(PLATFORM.replace("personal\\n", "personal\\n'; exit 3; printf '"))
    broken = call("status", "--json")
    assert broken.returncode != 0 and broken.stdout == "", broken
    assert call("status").returncode != 0
    platform.write_text(PLATFORM)

    # An action never runs because of the flag, and says it has no JSON.
    for action in (("rollback",), ("install",), ("system", "promote"), ("gc", "--apply"), ()):
        refused = call(*action, "--json")
        assert refused.returncode == 1 and refused.stdout == "" and "no tiene salida JSON" in refused.stderr, (action, refused)
    # An IPC argument belongs to the shell it calls.
    assert call("shell", "ipc", "target", "method", "--json").stdout.split()[-1] == "--json"
print("PASS: cortetsu --json reports status, generations, dotfiles, shell, doctor and version, and refuses actions")
