#!/usr/bin/env python3
"""Guard the isolated persistent desktop-entry launch contract."""

from pathlib import Path
import tempfile


REPO = Path(__file__).resolve().parents[2]
SOURCE = REPO / "cortetsu/modules/launcher/services/Apps.qml"
ACTION_SOURCE = REPO / "cortetsu/modules/launcher/services/Actions.qml"
APP_LIST = REPO / "cortetsu/modules/launcher/AppList.qml"
HELPER = REPO / "cortetsu/services/CortetsuProcessLauncher.qml"
SCRIPT = REPO / "cortetsu/bin/cortetsu-launch-persistent"
MANIFEST = REPO / "cortetsu/contracts/patch-debt.tsv"

text = SOURCE.read_text(encoding="utf-8")
actions = ACTION_SOURCE.read_text(encoding="utf-8")
app_list = APP_LIST.read_text(encoding="utf-8")
helper = HELPER.read_text(encoding="utf-8")
script = SCRIPT.read_text(encoding="utf-8")
manifest = MANIFEST.read_text(encoding="utf-8")

assert "Array.from(entry.command ?? [])" in text
assert "entry.workingDirectory" in text
assert "CortetsuProcessLauncher.launchPersistent" in text
assert "CortetsuProcessLauncher.launchPersistent" in actions
assert "CortetsuProcessLauncher.launchPersistent" in app_list
assert "launchPersistent" in helper
assert "cortetsu-launch-persistent" in helper
assert "/usr/bin/systemd-run" in script
assert "--scope" in script and "--collect" in script
assert "--)" in script
assert "CortetsuConfig.terminalCommand" in text
assert "wrap_term_launch.sh" in text
assert "GlobalConfig" not in text
assert "modules__launcher__services__Apps.qml.patch" not in manifest

# The shell runs without THP; launched apps must get the system policy back.
import os, shutil, subprocess
repo = Path(__file__).resolve().parents[2]
service = (repo / "config/systemd/user/cortetsu-shell.service").read_text()
launcher = (repo / "cortetsu/bin/cortetsu-launch-persistent").read_text()
assert "MemoryTHP=disable" in service
assert 'args+=(-- "${thp[@]}" "${command[@]}")' in launcher
assert "cortetsu-thp-exec\tcortetsu-desktop-runtime" in (repo / "cortetsu/native-helpers.tsv").read_text()
runtime = repo / "cortetsu/desktop-runtime-rs/target/release/cortetsu-desktop-runtime"
if runtime.exists():
    import ctypes
    def child(argv):
        def pre():
            ctypes.CDLL(None).prctl(41, 1, 0, 0, 0)  # PR_SET_THP_DISABLE, as MemoryTHP=disable
        return subprocess.run(argv, preexec_fn=pre, capture_output=True, text=True).stdout
    assert "THP_enabled:\t0" in child(["grep", "THP_enabled", "/proc/self/status"])
    assert "THP_enabled:\t1" in child([str(runtime), "cortetsu-thp-exec", "grep", "THP_enabled", "/proc/self/status"])

# Without the native runtime the wrapper still runs the app (it used to exit 1,
# which kept every persistent app from starting).
with tempfile.TemporaryDirectory() as tmp:
    fake = Path(tmp) / "bin"
    fake.mkdir()
    shutil.copy(repo / "cortetsu/bin/cortetsu-thp-exec", fake)
    ran = subprocess.run([str(fake / "cortetsu-thp-exec"), "echo", "launched"], capture_output=True, text=True,
                         env={**os.environ, "CORTETSU_RESOURCE_ROOT": tmp})
    assert ran.returncode == 0 and ran.stdout == "launched\n", ran
# A command reaches the app as it was asked for. systemd-run puts the value of a
# variable in the place of ${NAME}: an address from a QR code or a notice would
# carry it to its site, and the tmux session `$0` would vanish.
assert "--expand-environment=no" in launcher
if subprocess.run(["systemctl", "--user", "show-environment"], capture_output=True).returncode == 0:
    asked = ["$0", "https://example.org/?k=${CORTETSU_CANARY}", "a$$b", "%h"]
    ran = subprocess.run([str(SCRIPT), "--label", "test", "--", "printf", "%s\\n", *asked],
                         capture_output=True, text=True, timeout=20, env={**os.environ, "CORTETSU_CANARY": "leaked"})
    assert ran.stdout.splitlines() == asked, ran
# Only CortetsuProcessLauncher runs xdg-open: everything else calls openUri,
# so the apps it opens get their own scope and the system THP policy.
launcher_qml = repo / "cortetsu/services/CortetsuProcessLauncher.qml"
for qml in repo.joinpath("cortetsu").rglob("*.qml"):
    if qml != launcher_qml and "/tests/" not in str(qml):
        assert "xdg-open" not in qml.read_text(encoding="utf-8"), f"{qml}: use CortetsuProcessLauncher.openUri"

print("PASS: launcher desktop entries use isolated persistent user scopes")
