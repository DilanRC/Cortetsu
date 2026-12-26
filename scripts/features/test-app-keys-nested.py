#!/usr/bin/env python3
"""The keys of Obsidian, WhatsApp and Steam open the installed programs, in a nested Hyprland.

Every program runs for real, but in a sandbox without network, with an empty
HOME and its own /tmp, /dev/shm and processes: it finds neither the accounts
nor the instance the desktop already has open. Steam gets a copy of its client
without `config` or `userdata`, so it stops at the sign-in.

    test-app-keys-nested.py [obsidian] [whatsapp] [steam]

Without arguments: Obsidian and WhatsApp. Steam copies about 2 GB of client.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
import launcher_harness as H  # noqa: E402

CTRL, ALT, SUPER = 29, 56, 125
D, G, R = 32, 34, 19
STEAM = Path.home() / ".local/share/Steam"
STEAM_CLIENT = ("bootstrap.tar.xz", "clientui", "controller_base", "friends", "fonts", "graphics", "legacycompat", "linux32",
                "linux64", "package", "public", "resource", "servers", "steam", "steam.sh", "steamdeps.txt", "steamrt32",
                "steamrt64", "steamui", "tenfoot", "ubuntu12_32", "ubuntu12_64")
# name: (keys, class it must show, program the bind runs)
APPS = {
    "obsidian": ((SUPER, R), "obsidian", "obsidian"),
    "whatsapp": ((CTRL, SUPER, D), "zapzap", "flatpak"),
    "steam": ((SUPER, ALT, G), "steam", "steam"),
}


def sandbox(session: H.Session, program: str) -> None:
    """`program` first in the compositor's PATH, isolated from the desktop."""
    real = shutil.which(program)
    wrapper = session.base / "bin" / program
    wrapper.write_text(f"""#!/bin/sh
echo "{program} $*" >> "{session.launches}"
export DBUS_SESSION_BUS_ADDRESS="unix:path={session.base}/bus"
# ZapZap's web engine takes its own sandbox from Flatpak's portal, which this
# bus does not have; here there is no network to protect it from.
export QTWEBENGINE_DISABLE_SANDBOX=1
exec bwrap --dev-bind / / --tmpfs /dev/shm --tmpfs /tmp --bind /tmp/.X11-unix /tmp/.X11-unix \\
    --bind "{session.base}" "{session.base}" --bind "{session.runtime}" "{session.runtime}" \\
    --tmpfs /run/user --unshare-net --unshare-pid --proc /proc --die-with-parent \\
    "{real}" "$@" >> "{session.logs}/{program}.log" 2>&1
""")
    wrapper.chmod(0o755)


def main(session: H.Session, wanted: list[str]) -> None:
    # The harness turns binds into nothing; here they do run programs.
    config = session.home / ".config/hypr/hyprland.lua"
    config.write_text("".join(line for line in config.read_text().splitlines(True) if "cortetsu_noop" not in line))
    os.environ["PATH"] = f"{session.base / 'bin'}:/usr/bin"
    for name in wanted:
        sandbox(session, APPS[name][2])
    if "whatsapp" in wanted:
        # Past its first run, which waits for the browser to open its website.
        settings = session.home / ".var/app/com.rtosta.zapzap/config/ZapZap/ZapZap.conf"
        settings.parent.mkdir(parents=True)
        settings.write_text("[onboarding]\ninitial_setup_completed=true\n[system]\nconfirm_on_close=false\nstart_background=false\n"
                            "[website]\nopen_page=false\n")
    if "steam" in wanted:
        client = session.home / ".local/share/Steam"
        client.mkdir(parents=True)
        for entry in STEAM_CLIENT:
            if (STEAM / entry).exists():
                subprocess.run(["cp", "-a", "--reflink=auto", str(STEAM / entry), str(client)], check=True)
    session.start(outputs=2)
    session.focus_monitor(session.headless()[0])
    first = session.hjson("activeworkspace")["id"]

    def windows(kind: str) -> list[dict]:
        return [c for c in session.hjson("clients") or [] if kind in c["class"].lower()]

    def press(keys: tuple) -> None:
        for key in keys:
            session.send(f"key {key} 1")
            time.sleep(0.03)
        for key in reversed(keys):
            session.send(f"key {key} 0")

    def focused(kind: str, workspace: int) -> bool:
        window = session.hjson("activewindow") or {}
        return kind in window.get("class", "").lower() and window["workspace"]["id"] == workspace

    for step, name in enumerate(wanted):
        keys, kind, program = APPS[name]
        workspace = first + step * 2
        session.hyprctl("dispatch", f"hl.dsp.focus({{ workspace = {workspace} }})")
        time.sleep(0.4)
        press(keys)
        try:
            window = H.wait_for(lambda: next(iter(windows(kind)), None), f"ventana de {name}", 40)
        except AssertionError:
            print((session.logs / f"{program}.log").read_text()[-3000:] if (session.logs / f"{program}.log").exists() else "no se lanzó")
            print([(c["class"], c["title"]) for c in session.hjson("clients")])
            raise
        assert window["workspace"]["id"] == workspace, window
        time.sleep(3)
        print(f"ok  {name}: abre {window['class']!r} ({windows(kind)[0]['title']!r}) con {session.launches.read_text().splitlines()[-1]!r}", flush=True)
        if shot := os.environ.get("CORTETSU_TEST_SHOTS"):
            subprocess.run(["timeout", "8", "grim", "-o", session.headless()[0], f"{shot}/{name}.png"], env=session.env())
        if name == "steam":
            continue
        # Open elsewhere: it comes here, focused, and no second copy starts.
        launched = len(session.launches.read_text().splitlines())
        session.hyprctl("dispatch", f"hl.dsp.focus({{ workspace = {workspace + 1} }})")
        time.sleep(0.4)
        press(keys)
        H.wait_for(lambda: focused(kind, workspace + 1), f"{name} viene al espacio actual", 5)
        assert len(session.launches.read_text().splitlines()) == launched, "abrió una segunda copia"
        # Closed (to the tray, in the case of WhatsApp): the key brings it back.
        session.hyprctl("dispatch", "hl.dsp.window.close()")
        H.wait_for(lambda: not windows(kind), f"{name} se cierra", 10)
        time.sleep(2)
        press(keys)
        H.wait_for(lambda: focused(kind, workspace + 1), f"{name} vuelve tras cerrarlo", 60)
        print(f"ok  {name}: viene si está en otro espacio y vuelve si se cerró", flush=True)


wanted = sys.argv[1:] or ["obsidian", "whatsapp"]
missing = [*H.missing_tools(), *(tool for tool in ("bwrap", *(APPS[name][2] for name in wanted)) if not shutil.which(tool))]
if "whatsapp" in wanted and "flatpak" not in missing and subprocess.run(["flatpak", "info", "com.rtosta.zapzap"], capture_output=True).returncode:
    missing.append("com.rtosta.zapzap")
if missing:
    print(f"SKIP: faltan {', '.join(missing)}")
    sys.exit(77)
# Steam does not fit in a tmpfs /tmp.
with tempfile.TemporaryDirectory(prefix="ctak-", dir=Path.home() / ".cache" if "steam" in wanted else "/tmp") as temporary:
    nested = H.Session(Path(temporary))
    try:
        main(nested, wanted)
    finally:
        nested.stop()
print("PASS: cada atajo abre su programa")
