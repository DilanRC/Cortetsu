#!/usr/bin/env python3
from __future__ import annotations

import os
import shlex
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PLATFORM_CRATE = REPO / "cortetsu/platform-rs"


def platform_binary() -> Path:
    """The lifecycle migration is native since c372e671; build and use it."""
    subprocess.run(
        ["cargo", "build", "-q", "--manifest-path", str(PLATFORM_CRATE / "Cargo.toml")],
        check=True,
    )
    target = Path(os.environ.get("CARGO_TARGET_DIR", PLATFORM_CRATE / "target"))
    binary = target / "debug/cortetsu-platform"
    assert binary.is_file() and os.access(binary, os.X_OK), binary
    return binary


PLATFORM = platform_binary()
UNIT = REPO / "config/systemd/user/cortetsu-shell.service"
INSTALLER = REPO / "scripts/install-cortetsu.sh"

unit_text = UNIT.read_text(encoding="utf-8")
assert "Type=simple" in unit_text
# A shell started before PipeWire must still connect once the socket appears.
assert "Environment=QS_PIPEWIRE_IMMEDIATE_RECONNECT=1" in unit_text
# Quickshell's crash handler restarts by execve in the same PID: the dead
# image's helpers (nmcli monitor, the sleep inhibitor...) keep running unowned
# and its coredump fork and crash reporter stay as zombies. systemd must
# restart the whole cgroup instead.
assert "Environment=QS_DISABLE_CRASH_HANDLER=1" in unit_text
assert "Restart=on-failure" in unit_text
assert "KillMode=" not in unit_text or "KillMode=control-group" in unit_text
# A damaged QML cache file crashes qs (SIGSEGV), so a crash has to discard the
# cache or every restart would crash too; an ordinary stop has to keep it.
assert unit_text.count("ExecStopPost=") == 1
stop_post = next(line for line in unit_text.splitlines() if line.startswith("ExecStopPost="))
with tempfile.TemporaryDirectory(prefix="cortetsu-qmlcache-") as tmp:
    cache = Path(tmp) / "quickshell/qmlcache"
    script = shlex.split(stop_post.removeprefix("ExecStopPost="))
    script = [word.replace("%C", tmp).replace("$$", "$") for word in script]
    for result, kept in (("success", True), ("exit-code", True), ("signal", False), ("core-dump", False)):
        cache.mkdir(parents=True, exist_ok=True)
        (cache / "a.qmlc").write_bytes(b"x")
        subprocess.run(script, env={**os.environ, "SERVICE_RESULT": result}, check=True)
        assert cache.exists() == kept, result
        assert cache.parent.exists(), "only the QML cache goes"
# After a Hyprland crash the unit restarts before the new compositor is up: it
# waits for a signature that answers, and never longer than its limit.
start_pre = next(line for line in unit_text.splitlines() if line.startswith("ExecStartPre="))
assert "$" not in start_pre.replace("$$", ""), "systemd would expand a lone $ before sh sees it"
assert "timeout 1 hyprctl" in start_pre, "a hung compositor cannot hold the unit past its start limit"
with tempfile.TemporaryDirectory(prefix="cortetsu-startpre-") as tmp:
    calls = Path(tmp) / "calls"
    for name, body in {
        "systemctl": f'echo x >> {calls}; [ $(wc -l < {calls}) -ge "$READY" ] && echo HYPRLAND_INSTANCE_SIGNATURE=viva || echo HYPRLAND_INSTANCE_SIGNATURE=muerta',
        "hyprctl": '[ "$HYPRLAND_INSTANCE_SIGNATURE" = viva ] || exit 4',
        "sleep": ":",
    }.items():
        (Path(tmp) / name).write_text(f"#!/bin/sh\n{body}\n")
        (Path(tmp) / name).chmod(0o755)
    script = [word.replace("$$", "$") for word in shlex.split(start_pre.removeprefix("ExecStartPre="))]
    for ready, tries in ((1, 1), (4, 4), (999, 50)):
        calls.unlink(missing_ok=True)
        subprocess.run(script, env={**os.environ, "PATH": f"{tmp}:/usr/bin", "READY": str(ready)}, check=True, timeout=20)
        assert len(calls.read_text().splitlines()) == tries, (ready, calls.read_text())
exec_start = next(line for line in unit_text.splitlines() if line.startswith("ExecStart="))
assert "/usr/bin/qs" in exec_start
assert " -n" in exec_start
assert " -d" not in exec_start and "--daemonize" not in exec_start, (
    "systemd must own the foreground Quickshell process; daemonizing makes Type=simple go inactive"
)

installer_text = INSTALLER.read_text(encoding="utf-8")
assert "is-enabled --quiet cortetsu-shell.service" in installer_text
assert "no se reinicia automáticamente" in installer_text
assert "cortetsu shell reload" in installer_text
# The promoted generation is compiled into the QML cache after the commit, and
# failing to do so never fails the installation.
warm = installer_text.index("check-qml-compile.sh\" --warm")
assert installer_text.index("install-transaction commit") < warm
assert "|| printf 'WARN: no se pudo calentar" in installer_text[warm:warm + 400]
# The shell only reads that cache. Whoever deletes it or updates Qt gets it
# rewritten by its own unit, which the shell starts, never the shell itself.
shell_qml = (REPO / "cortetsu/shell.qml").read_text(encoding="utf-8")
assert "//@ pragma DefaultEnv QML_DISK_CACHE=aot,qmlc-read\n" in shell_qml
assert "Wants=cortetsu-qml-cache.service cortetsu-qml-cache.path" in unit_text
cache_unit = (UNIT.parent / "cortetsu-qml-cache.service").read_text(encoding="utf-8")
assert "ExecStart=%h/.local/bin/cortetsu-qml-cache --ensure %h/.config/quickshell/cortetsu/current\n" in cache_unit
assert "After=cortetsu-shell.service" in cache_unit, "never delays the shell"
cache_path = (UNIT.parent / "cortetsu-qml-cache.path").read_text(encoding="utf-8")
assert "PathChanged=/usr/lib/libQt6Qml.so.6\n" in cache_path and "PathChanged=/usr/bin/quickshell\n" in cache_path
manifest = (REPO / "dotfiles/manifest.toml").read_text(encoding="utf-8")
assert all(f'source = "config/systemd/user/cortetsu-qml-cache.{kind}"' in manifest for kind in ("service", "path"))
assert "las aplicaciones persistentes usan scopes independientes" in installer_text
assert "systemctl --user restart cortetsu-shell.service" not in installer_text
cli_text = (REPO / "scripts/cortetsu").read_text(encoding="utf-8")
assert "shell_restart_allowed" not in cli_text
assert "pgrep -x ChatGPT" not in cli_text
assert "esta operación de ciclo de vida queda bloqueada" not in cli_text
assert "shell_reload()" in cli_text
assert 'qs ipc --pid "$pid" call cortetsu-shell reload' in cli_text
assert '[[ "$after" == "$pid" ]]' in cli_text
shell_text = (REPO / "cortetsu/modules/ShellLifecycle.qml").read_text(encoding="utf-8")
assert 'target: "cortetsu-shell"' in shell_text
assert "Quickshell.reload(false);" in shell_text

with tempfile.TemporaryDirectory(prefix="cortetsu-shell-lifecycle-") as tmp:
    root = Path(tmp)
    home = root / "home"
    data = root / "data"
    hypr = home / ".config/hypr/hyprland"
    hypr.mkdir(parents=True)

    execs = hypr / "execs.lua"
    keybinds = hypr / "keybinds.lua"
    stale_backup = hypr / "keybinds.lua.bak"

    execs.write_text(
        'hl.exec_cmd("caelestia shell -d")\n'
        'hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/caelestia-wallpaper-color-daemon")\n',
        encoding="utf-8",
    )
    keybinds.write_text(
        'hl.dispatch(hl.dsp.exec_cmd("caelestia shell -d"))\n'
        'create_bind("CTRL + SUPER + SHIFT + R", hl.dsp.exec_cmd("qs -c caelestia kill"), release)\n'
        'hl.dsp.exec_cmd("qs -c caelestia kill; sleep .1; caelestia shell -d")\n'
        'create_bind(vars.kbScreenshot, hl.dsp.exec_cmd("caelestia screenshot"), locked)\n',
        encoding="utf-8",
    )
    stale_backup.write_text('caelestia shell -d\n', encoding="utf-8")

    env = os.environ.copy()
    env.update(HOME=str(home), CORTETSU_DATA_ROOT=str(data))

    scan = subprocess.run(
        [str(PLATFORM), "shell_lifecycle", "scan", "--home", str(home)],
        cwd=REPO,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    assert scan.returncode == 1
    assert "execs.lua" in scan.stdout and "keybinds.lua" in scan.stdout

    migrated = subprocess.run(
        [str(PLATFORM), "shell_lifecycle", "migrate", "--home", str(home)],
        cwd=REPO,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=True,
    )
    assert "MIGRATED lifecycle=" in migrated.stdout
    assert "BACKUP lifecycle=" in migrated.stdout

    execs_text = execs.read_text(encoding="utf-8")
    keybinds_text = keybinds.read_text(encoding="utf-8")
    assert "caelestia shell -d" not in execs_text
    assert "caelestia shell -d" not in keybinds_text
    assert "qs -c caelestia kill" not in keybinds_text
    assert "systemctl --user start cortetsu-shell.service" in execs_text
    assert "systemctl --user start cortetsu-shell.service" in keybinds_text
    assert "systemctl --user stop cortetsu-shell.service" in keybinds_text
    assert "systemctl --user restart cortetsu-shell.service" in keybinds_text
    shipped = (REPO / "dotfiles/home/.config/hypr/hyprland/keybinds.lua").read_text(encoding="utf-8")
    restore = shipped.split("create_bind(vars.kbRestoreLock,", 1)[1].split("create_bind(", 1)[0]
    assert "end, locked)" in restore, "restoring the lock screen works while the session is locked"
    assert "caelestia screenshot" not in keybinds_text
    assert "cortetsu screenshot" in keybinds_text
    assert stale_backup.read_text(encoding="utf-8") == "caelestia shell -d\n"

    backups = list((data / "migrations").glob("*/hypr-shell-lifecycle/.config/hypr/hyprland/execs.lua"))
    assert backups, "expected a backup of active Hyprland lifecycle config"
    assert "caelestia shell -d" in backups[0].read_text(encoding="utf-8")

    verify = subprocess.run(
        [str(PLATFORM), "shell_lifecycle", "verify", "--home", str(home)],
        cwd=REPO,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=True,
    )
    assert "PASS: Hyprland shell lifecycle is systemd-owned" in verify.stdout

    second = subprocess.run(
        [str(PLATFORM), "shell_lifecycle", "migrate", "--home", str(home)],
        cwd=REPO,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=True,
    )
    assert "already reconciled" in second.stdout

print("PASS: systemd owns foreground Quickshell; Hyprland lifecycle migration is backed up and idempotent")
