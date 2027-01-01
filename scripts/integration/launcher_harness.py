"""Nested Hyprland + isolated Cortetsu shell + virtual input, for launcher tests.

Everything runs against a throwaway compositor: its own XDG_RUNTIME_DIR, a
temporary HOME, a private D-Bus session bus, and a virtual keyboard/pointer
that connect only to the nested WAYLAND_DISPLAY. The desktop session never
receives an event. Startup programs from the Lua config are not run.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import time

from nested_gpu import MESA_ONLY, compositor_env

REPO = Path(__file__).resolve().parents[2]
# The shell renders as in the session: Qt's RHI on Mesa (MESA_ONLY keeps the
# NVIDIA driver unloaded). The software backend's render thread crashes in Qt
# 6.12 when a QtQuick.Shapes item goes away mid-frame
# (QQuickShapeSoftwareRenderNode::render reads the item's window), a path the
# session never takes. CORTETSU_TEST_QUICK_BACKEND=software brings it back.
QUICK_BACKEND = ({"QT_QUICK_BACKEND": os.environ["CORTETSU_TEST_QUICK_BACKEND"]}
                 if os.environ.get("CORTETSU_TEST_QUICK_BACKEND") else {})
HERE = Path(__file__).resolve().parent
HYPRCTL = os.environ.get("CORTETSU_TEST_HYPRCTL") or shutil.which("hyprctl") or "hyprctl"

# evdev codes
KEY_LEFTMETA, KEY_ESC, KEY_A, KEY_E, KEY_DOWN, KEY_RIGHT, KEY_RETURN = 125, 1, 30, 18, 108, 106, 28
KEY_1 = 2
KEY_LEFTALT, KEY_TAB, KEY_LEFTSHIFT, KEY_Q, KEY_GRAVE = 56, 15, 42, 16, 41
BTN_LEFT = 272


def settled(read, what: str, timeout: float = 20.0, quiet: float = 0.3):
    """The first value of `read()` that holds for `quiet` seconds.

    The Hub lays itself out again when an island appears (its Grid on the
    next polish, then a short glide): a rect read at once can point at the
    island next to the one meant, and the click lands there.
    """
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        value = read()
        if value and value == last:
            return value
        last = value
        time.sleep(quiet)
    raise AssertionError(f"timeout esperando que se asiente: {what}")


def wait_for(predicate, what: str, timeout: float = 20.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = predicate()
        if value:
            return value
        time.sleep(0.05)
    raise AssertionError(f"timeout esperando: {what}")


def missing_tools() -> list[str]:
    return [tool for tool in ("Hyprland", "qs", "cc", "wayland-scanner", "pkg-config", "dbus-daemon")
            if not shutil.which(tool)]


def build_vinput(out: Path) -> Path:
    out.mkdir(parents=True, exist_ok=True)
    for proto in ("virtual-keyboard-unstable-v1", "wlr-virtual-pointer-unstable-v1"):
        xml = HERE / "protocols" / f"{proto}.xml"
        subprocess.run(["wayland-scanner", "client-header", xml, out / f"{proto}-client-protocol.h"], check=True)
        subprocess.run(["wayland-scanner", "private-code", xml, out / f"{proto}-protocol.c"], check=True)
    flags = subprocess.run(["pkg-config", "--cflags", "--libs", "wayland-client", "xkbcommon"],
                           check=True, text=True, capture_output=True).stdout.split()
    binary = out / "vinput"
    subprocess.run(["cc", "-O1", "-Wall", f"-I{out}", str(HERE / "vinput.c"),
                    *map(str, out.glob("*-protocol.c")), "-o", str(binary), *flags], check=True)
    return binary


def compose_runtime(destination: Path) -> Path:
    """Same layout build-runtime.sh produces, without its regression suite."""
    src = REPO / "cortetsu"
    for name in ("modules", "components", "utils", "services", "theme"):
        shutil.copytree(src / name, destination / name, symlinks=True, dirs_exist_ok=True)
    shutil.copy(src / "shell.qml", destination / "shell.qml")
    shutil.copytree(src / "assets", destination / "assets", symlinks=True, dirs_exist_ok=True)
    # build-runtime.sh composes with the native platform helper; compose-panels.py
    # left with the native migration (c372e67).
    platform = os.environ.get("CORTETSU_PLATFORM") or str(REPO / "dist/native/cortetsu-platform")
    subprocess.run([platform, "compose-panels", str(destination)], check=True, stdout=subprocess.DEVNULL)
    return destination


def write_hypr_config(home: Path) -> None:
    generation = home.parent / "generation/home/.config/hypr"
    shutil.copytree(REPO / "dotfiles/home/.config/hypr", generation, symlinks=True)
    shutil.copy(REPO / "config/hypr-user.lua", generation / "hypr-user.lua")
    hypr = home / ".config/hypr"
    hypr.mkdir(parents=True)
    for entry in generation.iterdir():
        if entry.name != "hyprland.lua":
            (hypr / entry.name).symlink_to(entry, target_is_directory=entry.is_dir())
    (hypr / "hyprland.lua").write_text(
        "-- Test loader: no startup programs, and binds never run programs.\n"
        "hl.exec_cmd = function() end\n"
        'local cortetsu_noop = hl.dsp.exec_cmd("true")\n'
        "hl.dsp.exec_cmd = function() return cortetsu_noop end\n"
        f'dofile("{generation}/hyprland.lua")\n'
        # Same release semantics, no animations to wait for.
        'hl.config({ animations = { enabled = false }, misc = { disable_hyprland_logo = true } })\n'
        # Side by side, never overlapping: the nested window and extra outputs.
        'hl.monitor({ output = "WAYLAND-1", mode = "preferred", position = "0x0", scale = 1 })\n'
        'hl.monitor({ output = "HEADLESS-1", mode = "1280x720", position = "auto-right", scale = 1 })\n'
        'hl.monitor({ output = "HEADLESS-2", mode = "1280x720", position = "auto-right", scale = 1 })\n'
        # The desktop's own keyboard and pointer reach the nested compositor
        # when the real pointer crosses its window; Hyprland ORs every
        # keyboard's modifiers into bind matching, so a real Super would leak
        # into the test. Only the virtual devices drive it.
        'hl.device({ name = "wl_keyboard", enabled = false })\n'
        'hl.device({ name = "wl_pointer", enabled = false })\n')


class Session:
    def __init__(self, base: Path):
        self.base = base
        self.home = base / "home"
        self.logs = base / "logs"
        self.logs.mkdir()
        write_hypr_config(self.home)
        shell = compose_runtime(self.home / ".config/quickshell/cortetsu/gen")
        (self.home / ".config/quickshell/cortetsu/current").symlink_to(shell)
        self.shell_dir = self.home / ".config/quickshell/cortetsu/current"
        self.vinput_bin = build_vinput(base / "vinput")
        self.launches = base / "launches.log"
        self.write_fixtures()
        self.compositor = self.shell = self.input = self.bus = self.client = None
        self.scaled: dict[str, float] = {}
        self.extra_clients: list = []
        # Hyprland's sockets live at $XDG_RUNTIME_DIR/hypr/<62-char signature>/
        # .socket2.sock and sun_path holds 107 bytes. A longer path is
        # truncated: both sockets collapse into ".socket.so", hyprctl still
        # works, and Quickshell never connects, so QML sees no monitors and no
        # focus. A short directory of its own keeps any caller's base valid;
        # created last, so a failed __init__ leaves nothing behind (stop() removes it).
        self.runtime = Path(tempfile.mkdtemp(prefix="czr", dir="/tmp"))

    def write_fixtures(self) -> None:
        """Fixture applications and a launcher stub that only records argv.

        PATH holds the stub and the system binaries, never ~/.local/bin, so no
        real Cortetsu helper (scopes, brightness, vibrance) runs from here.
        """
        bin_dir = self.base / "bin"
        bin_dir.mkdir()
        stub = bin_dir / "cortetsu-launch-persistent"
        stub.write_text(f'#!/bin/sh\nprintf "%s\\n" "$*" >> "{self.launches}"\n')
        stub.chmod(0o755)
        apps = self.base / "share/applications"
        apps.mkdir(parents=True)
        for index in range(6):
            (apps / f"probe{index}.desktop").write_text(
                "[Desktop Entry]\nType=Application\n"
                f"Name=Probe {index}\nExec=/bin/true probe{index}\nIcon=application-x-executable\n")

    # environment -------------------------------------------------------
    def env(self) -> dict:
        signature = next((self.runtime / "hypr").iterdir()).name
        return {
            "HOME": str(self.home), "PATH": f"{self.base / 'bin'}:/usr/bin", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8",
            "XDG_DATA_DIRS": str(self.base / "share"),
            "XDG_RUNTIME_DIR": str(self.runtime), "XDG_CONFIG_HOME": str(self.home / ".config"),
            "XDG_STATE_HOME": str(self.home / ".local/state"), "XDG_DATA_HOME": str(self.home / ".local/share"),
            "XDG_CACHE_HOME": str(self.home / ".cache"), "WAYLAND_DISPLAY": self.socket,
            "HYPRLAND_INSTANCE_SIGNATURE": signature, "QT_QPA_PLATFORM": "wayland",
            "XDG_CURRENT_DESKTOP": "Hyprland",
            "DBUS_SESSION_BUS_ADDRESS": self.bus_address, "QT_NO_XDG_DESKTOP_PORTAL": "1",
            **MESA_ONLY, **QUICK_BACKEND,
        }

    def start_bus(self) -> None:
        # No <servicedir>: nothing is ever bus-activated (portals, notifiers),
        # so the shell's session-bus services only talk to each other.
        config = self.base / "bus.conf"
        config.write_text(
            "<!DOCTYPE busconfig PUBLIC \"-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN\" "
            "\"http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd\">\n"
            f"<busconfig><type>session</type><listen>unix:path={self.base}/bus</listen>"
            "<policy context=\"default\"><allow send_destination=\"*\" eavesdrop=\"true\"/>"
            "<allow eavesdrop=\"true\"/><allow own=\"*\"/></policy></busconfig>\n")
        self.bus = subprocess.Popen(["dbus-daemon", f"--config-file={config}", "--nofork", "--print-address"],
                                    stdout=subprocess.PIPE, text=True, start_new_session=True,
                                    env=dict(os.environ, XDG_RUNTIME_DIR=str(self.runtime)))
        self.bus_address = self.bus.stdout.readline().strip()
        assert self.bus_address, "dbus-daemon de prueba no arrancó"

    def start(self, outputs: int = 1) -> None:
        self.start_bus()
        parent = os.environ["WAYLAND_DISPLAY"]
        parent_socket = parent if parent.startswith("/") else str(Path(os.environ["XDG_RUNTIME_DIR"]) / parent)
        env = {"HOME": str(self.home), "PATH": os.environ["PATH"], "LANG": "C.UTF-8",
               "XDG_RUNTIME_DIR": str(self.runtime), "WAYLAND_DISPLAY": parent_socket}
        self.compositor = subprocess.Popen(["Hyprland"], cwd=self.base, env=compositor_env(env, self.base), start_new_session=True,
                                           stdout=(self.logs / "hyprland.log").open("w"), stderr=subprocess.STDOUT)
        self.socket = wait_for(lambda: next((p.name for p in self.runtime.glob("wayland-*[0-9]")), None),
                               "socket del Hyprland anidado")
        wait_for(lambda: (self.runtime / "hypr").is_dir() and any((self.runtime / "hypr").iterdir())
                 and self.monitors(), "IPC del Hyprland anidado")
        sockets = {p.name for p in next((self.runtime / "hypr").iterdir()).iterdir()}
        assert {".socket.sock", ".socket2.sock"} <= sockets, f"sockets de Hyprland truncados: {sorted(sockets)}"
        for _ in range(outputs - 1):
            self.hyprctl("output", "create", "headless")
        wait_for(lambda: len(self.monitors()) == outputs, f"{outputs} salidas")
        # Before the shell starts, so every surface is born at its final scale.
        if os.environ.get("CORTETSU_TEST_SCALES"):
            self.apply_scales(os.environ["CORTETSU_TEST_SCALES"])
        self.start_shell("w")
        self.input = subprocess.Popen([str(self.vinput_bin)], env=self.env(), text=True, start_new_session=True,
                                      stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        assert self.input.stdout.readline().strip() == "ready", "vinput no arrancó"
        time.sleep(1.0)
        if os.environ.get("CORTETSU_TEST_HUB_MIXED") and self.headless():
            self.give_compact_hub(self.headless()[0])

    def apply_scales(self, scales: str) -> None:
        """Give the headless outputs, in order (HEADLESS-2 before HEADLESS-10), the scales of a list like "1,1.5".

        CORTETSU_TEST_SCALES makes any nested test run on outputs of different
        scales (the mixed-scale case of the F4 criterion). What was asked is
        kept in `self.scaled` ({output: scale}). Hyprland moves a scale that
        leaves a fractional logical size to a nearby one (1280x720 at 1.5 came
        back as 1.6), and then the wait below times out. A scaled output
        therefore gets 1920x1080, valid for the scales that divide both sides
        exactly: 1.25 (1536x864), 1.5 (1280x720), 2 (960x540), 1.6, 2.5... but
        not 1.75 or 3. An output at scale 1 keeps 1280x720.
        """
        values = [float(value) for value in scales.split(",")]
        names = sorted(self.headless(), key=lambda n: (n.rpartition("-")[0], int(n.rpartition("-")[2] or 0)))
        # A test with fewer outputs of its own takes as many scales as it has.
        if len(values) > len(names):
            print(f"escalas: {len(names)} de {len(values)}, esta prueba no tiene más salidas propias", flush=True)
        self.scaled = dict(zip(names, values))
        for name, scale in self.scaled.items():
            mode = "1280x720" if scale == 1 else "1920x1080"
            self.hyprctl("eval", f'hl.monitor({{ output = "{name}", mode = "{mode}", position = "auto-right", scale = {scale} }})')
        wait_for(lambda: all(abs(next(m for m in self.monitors() if m["name"] == n)["scale"] - v) < 1e-6
                             for n, v in self.scaled.items()), f"escalas {scales}")

    def screen_key(self, name: str) -> str:
        """The key of `name` in preferences.json `screens` (ScreenPrefs.keyFor)."""
        entry = next(m for m in self.monitors() if m["name"] == name)
        return f"{entry.get('model', '').strip()} {entry.get('serial', '').strip()}".strip() or name

    def rewrite_preferences(self, change) -> None:
        """Stops the shell, lets `change(data)` edit preferences.json and starts it again."""
        preferences = self.home / ".config/cortetsu/preferences.json"
        os.killpg(self.shell.pid, signal.SIGTERM)
        self.shell.wait(10)
        data = json.loads(preferences.read_text()) if preferences.exists() else {"schema": 1}
        change(data)
        preferences.parent.mkdir(parents=True, exist_ok=True)
        preferences.write_text(json.dumps(data))
        self.start_shell()

    def give_compact_hub(self, name: str) -> None:
        """A compact Hub of its own on `name`, so a Hub test runs with two densities at once."""
        entry = {"label": name, "name": name, "overrides": {"hub.density": "compact"}}
        self.rewrite_preferences(lambda data: data.setdefault("screens", {}).update({self.screen_key(name): entry}))

        def thicknesses() -> dict:
            out = self.ipc("bottomHub", "inspect").stdout or "[]"
            return {s["screen"]: s["thickness"] for s in json.loads(out)}
        seen = wait_for(lambda: (t := thicknesses()).get(name) == 46 and len(set(t.values())) == 2 and t,
                        f"dos densidades de Hub, compacta en {name}")
        print(f"densidades de Hub por salida: {seen}", flush=True)

    def start_shell(self, log_mode: str = "a") -> None:
        self.shell = subprocess.Popen(["qs", "-p", str(self.shell_dir)], env=self.env(), start_new_session=True,
                                      stdout=(self.logs / "qs.log").open(log_mode), stderr=subprocess.STDOUT)
        wait_for(lambda: self.ipc("drawers", "list").returncode == 0, "IPC de Cortetsu",
                 timeout=60)

    def restart_shell(self) -> None:
        """The nested shell again on the same home, for what it reads only at start (preferences)."""
        os.killpg(self.shell.pid, signal.SIGTERM)
        self.shell.wait(10)
        self.start_shell()

    def stop(self) -> None:
        for process in (*self.extra_clients, self.client, self.input, self.shell, self.compositor, self.bus):
            if process and process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                try:
                    process.wait(10)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
        self.sweep()
        shutil.rmtree(self.runtime, ignore_errors=True)
        self.keep_crash_reports()

    def crash_reports(self) -> list[Path]:
        """Reports written by Quickshell's crash handler since start().

        The handler restarts the shell with execve in the same PID, so a test
        that only watches the process can pass straight through a crash. The
        report (with a symbolised stack) goes to XDG_CACHE_HOME, which is
        inside this test's temporary HOME.
        """
        root = self.home / ".cache/quickshell/crashes"
        return sorted(p for p in root.iterdir() if p.is_dir()) if root.is_dir() else []

    def keep_crash_reports(self) -> Path | None:
        """Copy crash reports and logs out of the temporary HOME before the
        caller deletes it. CORTETSU_TEST_CRASH_DIR overrides the target."""
        reports = self.crash_reports()
        if not reports:
            return None
        root = Path(os.environ.get("CORTETSU_TEST_CRASH_DIR")
                    or Path.home() / ".local/state/cortetsu/test-crashes")
        target = root / f"{time.strftime('%Y%m%d-%H%M%S')}-{os.getpid()}"
        for report in reports:
            shutil.copytree(report, target / report.name, dirs_exist_ok=True)
        shutil.copytree(self.logs, target / "logs", dirs_exist_ok=True)
        print(f"CRASH: {len(reports)} informe(s) de Quickshell conservado(s) en {target}", flush=True)
        return target

    def sweep(self) -> list[int]:
        """Kill anything still running with this test's runtime directory.

        The shell's helpers (dbus-monitor, nmcli monitor, systemd-inhibit
        holding a real logind delay lock) outlive it when it is not in a
        cgroup; detached ones leave the process group. Matching on the
        private XDG_RUNTIME_DIR can only ever hit this test's processes.
        """
        marker = f"XDG_RUNTIME_DIR={self.runtime}".encode()
        killed = []
        for _ in range(3):
            found = []
            for entry in Path("/proc").iterdir():
                if not entry.name.isdigit() or int(entry.name) == os.getpid():
                    continue
                try:
                    if marker in (entry / "environ").read_bytes().split(b"\0"):
                        found.append(int(entry.name))
                except OSError:
                    continue
            if not found:
                break
            for pid in found:
                try:
                    os.kill(pid, signal.SIGKILL)
                    killed.append(pid)
                except ProcessLookupError:
                    pass
            time.sleep(0.3)
        return killed

    def start_client(self, name: str = "cortetsu-probe", sink_name: str = "client-keys.txt", click: bool = True) -> Path:
        """A terminal whose stdin lands in a file: proves where keys go.

        The first call keeps the client in `self.client`; further ones (other
        classes, other workspaces) join `self.extra_clients`. `click=False`
        focuses the window with a dispatcher instead of the pointer.
        """
        sink = self.base / sink_name
        sink.touch()
        known = {c["address"] for c in self.hjson("clients") or []}
        process = subprocess.Popen(
            ["kitty", "--config", "NONE", "-o", "confirm_os_window_close=0", "--class", name, "sh", "-c", f"stty raw -echo; cat > {sink}"],
            env=self.env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        if self.client is None:
            self.client = process
        else:
            self.extra_clients.append(process)
        client = wait_for(lambda: next((c for c in self.hjson("clients") or []
                                        if c.get("class") == name and c["address"] not in known), None),
                          "ventana cliente", timeout=20)
        time.sleep(0.8)
        if click:
            self.click(client["at"][0] + client["size"][0] // 2, client["at"][1] + client["size"][1] // 2)
        else:
            # The test config does not focus a window when it maps; do what a
            # focus bind would, without moving the pointer.
            self.hyprctl("dispatch", f'hl.dsp.focus({{ window = "address:{client["address"]}" }})')
        wait_for(lambda: (self.hjson("activewindow") or {}).get("class") == name, "foco del cliente", timeout=5)
        return sink

    # queries -----------------------------------------------------------
    def hyprctl(self, *args: str) -> str:
        return subprocess.run([HYPRCTL, *args], text=True, capture_output=True, env=self.env(), timeout=10).stdout

    def hjson(self, *args: str):
        try:
            return json.loads(self.hyprctl(*args, "-j") or "null")
        except ValueError:
            return None

    def monitors(self) -> list[dict]:
        return self.hjson("monitors") or []

    @staticmethod
    def area(monitor: dict) -> dict:
        """What a monitor takes in the layout: its pixels over its scale, turned if it is."""
        width, height = (round(monitor[side] / monitor["scale"]) for side in (("height", "width") if monitor["transform"] % 2 else ("width", "height")))
        return {"x": monitor["x"], "y": monitor["y"], "width": width, "height": height}

    def ipc(self, target: str, method: str, *args: str, timeout: float = 10) -> subprocess.CompletedProcess:
        return subprocess.run(["qs", "ipc", "-p", str(self.shell_dir), "call", target, method, *args],
                              text=True, capture_output=True, env=self.env(), timeout=timeout)

    def headless(self) -> list[str]:
        """Outputs with their own frame clock.

        WAYLAND-1 is a window inside the desktop session: it only gets frames
        when the parent compositor paints it, so a client commit there can
        wait seconds (seen as a launcher that changed state but not its
        surface). Scenarios run on headless outputs only.
        """
        return [m["name"] for m in self.monitors() if m["name"].startswith("HEADLESS-")]

    def focused_monitor(self) -> str:
        return next((m["name"] for m in self.monitors() if m["focused"]), "")

    def focus_monitor(self, name: str) -> None:
        """Move the pointer to a monitor's centre, as a user would."""
        monitor = next(m for m in self.monitors() if m["name"] == name)
        self.move(monitor["x"] + monitor["width"] // 2, monitor["y"] + monitor["height"] // 2)
        # Pointer motion alone does not move monitor focus while a layer
        # holds the keyboard after typing; the dispatcher does, like a
        # focus-monitor keybind would.
        self.hyprctl("dispatch", f'hl.dsp.focus({{ monitor = "{name}" }})')
        try:
            wait_for(lambda: self.focused_monitor() == name, f"foco en {name}", timeout=5)
        except AssertionError as exc:
            raise AssertionError(f"{exc}; focused={self.focused_monitor()} cursor={self.hyprctl('cursorpos').strip()} "
                                 f"layers={[(l['monitor'], l['namespace']) for l in self.launcher_layers()]}") from None
        time.sleep(0.2)

    def launcher_states(self) -> dict[str, bool]:
        """Launcher flag of every screen, read without moving focus."""
        result = self.ipc("drawers", "launcherScreens")
        assert result.returncode == 0, result.stderr
        open_screens = set(result.stdout.split())
        return {m["name"]: m["name"] in open_screens for m in self.monitors()}

    def launcher_open(self) -> bool:
        """Launcher state of the focused monitor, read through the shell's own IPC."""
        return self.ipc("drawers", "isOpen", "launcher").stdout.strip() == "1"

    def launcher_layers(self) -> list[dict]:
        layers = []
        for monitor, data in (self.hjson("layers") or {}).items():
            for level in data.get("levels", {}).values():
                layers += [dict(layer, monitor=monitor) for layer in level if layer.get("namespace") == "cortetsu-launcher"]
        return layers

    def keyboard_layer(self) -> str:
        """Namespace of the layer surface holding keyboard focus, if any."""
        return (self.hjson("activelayer") or {}).get("namespace", "") if self.hjson("activelayer") else ""

    # input -------------------------------------------------------------
    def send(self, command: str) -> None:
        self.input.stdin.write(command + "\n")
        self.input.stdin.flush()
        assert self.input.stdout.readline().strip() == "ok", command

    def tap(self, key: int, hold: float = 0.03) -> None:
        self.send(f"key {key} 1")
        time.sleep(hold)
        self.send(f"key {key} 0")

    def chord(self, modifier: int, key: int) -> None:
        self.send(f"key {modifier} 1")
        time.sleep(0.03)
        self.tap(key)
        time.sleep(0.03)
        self.send(f"key {modifier} 0")

    def move(self, x: int, y: int) -> None:
        """Absolute position in the layout of all monitors."""
        areas = [self.area(m) for m in self.monitors()]
        width = max(a["x"] + a["width"] for a in areas)
        height = max(a["y"] + a["height"] for a in areas)
        self.send(f"move {x} {y} {width} {height}")

    def click(self, x: int, y: int) -> None:
        self.move(x, y)
        time.sleep(0.05)
        self.send(f"button {BTN_LEFT} 1")
        time.sleep(0.03)
        self.send(f"button {BTN_LEFT} 0")
