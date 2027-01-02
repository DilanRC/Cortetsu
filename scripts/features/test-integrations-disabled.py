#!/usr/bin/env python3
"""An integration that is off does nothing: one case for each authorized one.

The real services and surfaces run inside Quickshell (offscreen), every page
that can reach an integration open at once: Dashboard, Calendar, Orbital,
desktop widgets, the Ajustes pages and the Integrations Center, which goes
through every one of its sections. curl, gh, the Cortetsu helpers and the
VPN clients are doubles that record how they are called; inotify records which
credentials and caches are opened; Qt's own compile cache records which QML
files the engine compiled.

- With all of them on, every integration leaves each trace listed in CASES.
  Without this control the rest would pass on an empty log.
- With all on but one, none of the traces of that one appear. The others being
  on is the harder case: a shared page must not leak the one that is off.
- With all of them off nothing external runs, no credential is opened and no
  integration QML is compiled; its switch in Ajustes is all that is left.
- A service that fails says so on its page.
- Turning all of them off while they run stops what they had started.
- The ones authorized but not justified have no code to turn off: nothing that
  ships names their id, their tool or their API.
- New installations start with none, an update keeps what was in use.

Usage: test-integrations-disabled.py [INT-ID ...]
"""
import concurrent.futures
import csv
import ctypes
import datetime
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from settings_harness import ORBITAL_QUALITY_API, STUBS  # noqa: E402

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
REGISTRY = REPO / "docs/roadmap/4.0-borrador/integraciones-registro.csv"

# call: a recorded command. open: a file of the user's home. qml: a file the
# engine compiled. ui: `objectName` or text of a visible item.
CASES = {
    "INT-PROD-01": [("call", r"^cortetsu-calendar sync"), ("open", "calendar-events.json"),
                    ("open", "calendar-selection.json"), ("ui", "#calendarSync"), ("ui", "Evento de prueba"),
                    ("call", r"^cortetsu-center calendar "), ("qml", "modules/center/sections/CalendarSection.qml")],
    "INT-PROD-02": [("call", r"^cortetsu-calendar sync --tasks"), ("qml", "modules/calendar/TasksChip.qml"),
                    ("ui", "Google Tasks (chip)"), ("ui", "Tarea de prueba"),
                    ("call", r"^cortetsu-center tasks "), ("qml", "modules/center/sections/TasksSection.qml")],
    "INT-DEV-01": [("call", r"^cortetsu-github"), ("qml", "services/integrations/GitHubNotifications.qml"),
                   ("ui", "3 sin leer"),
                   ("call", r"^cortetsu-center github "), ("qml", "modules/center/sections/GitHubSection.qml")],
    "INT-DEV-02": [("call", r"^cortetsu-vercel"), ("qml", "services/integrations/VercelDeployments.qml"),
                   ("ui", "2 fallidos en 7 días"),
                   ("call", r"^cortetsu-center vercel "), ("qml", "modules/center/sections/VercelSection.qml")],
    "INT-DEV-03": [("call", r"^warp-cli"), ("call", r"^cortetsu-center warp "), ("qml", "modules/center/sections/WarpSection.qml")],
    "INT-DISP-05": [("call", r"^tailscale"), ("call", r"^cortetsu-center tailscale "), ("qml", "modules/center/sections/TailscaleSection.qml")],
    "INT-DEV-04": [("call", r"^cortetsu-arch-news"), ("ui", "Noticia de prueba"),
                   ("call", r"^cortetsu-center news "), ("qml", "modules/center/sections/NewsSection.qml")],
    "INT-DEV-05": [("call", r"^cortetsu-system-updates(?!.*--skip-aur)"), ("call", r"^pkexec .*install all$"),
                   ("call", r"^cortetsu-center aur "), ("qml", "modules/center/sections/AurSection.qml")],
    "INT-DEV-06": [("call", r"^cortetsu-system-update cves"), ("ui", "Resumen de OSV")],
    "INT-DEV-07": [("call", r"^cortetsu-system-update advisories"), ("ui", "#advisoriesSummary"),
                   ("call", r"^cortetsu-center security "), ("qml", "modules/center/sections/SecuritySection.qml")],
    "INT-PERS-01": [("call", r"^cortetsu-orbital wallhaven"), ("qml", "modules/wallpaper/WallhavenTab.qml"),
                    ("qml", "modules/wallpaper/WallhavenBrowser.qml"), ("ui", "#wallhavenSearch")],
    "INT-PERS-02": [("call", r"^cortetsu-orbital workshop"), ("qml", "modules/wallpaper/WorkshopTab.qml"),
                    ("qml", "modules/wallpaper/WorkshopBrowser.qml"), ("ui", "#weTab-workshop"), ("ui", "#weTab-discover"),
                    ("qml", "modules/center/sections/WorkshopSection.qml")],
    "INT-PERS-03": [("qml", "services/integrations/WeatherWallpaper.qml"), ("call", r"^wallpaper .*/clima/"),
                    ("call", r"^cortetsu-center climate "), ("qml", "modules/center/sections/ClimateSection.qml")],
    "INT-INFO-01": [("call", r"^curl .*open-meteo\.com"), ("qml", "services/integrations/WeatherFeed.qml"),
                    ("qml", "modules/desktop/widgets/WeatherWidget.qml"),
                    ("qml", "modules/dashboard/DashWeatherSummary.qml"), ("ui", "Clima (pestaña)"),
                    ("call", r"^cortetsu-center weather "), ("qml", "modules/center/sections/WeatherSection.qml")],
    "INT-INFO-02": [("call", r"^curl .*nominatim"), ("open", "cities.json"), ("ui", "Ciudad de prueba"),
                    ("call", r"^cortetsu-center map "), ("qml", "modules/center/MapView.qml")],
    "INT-PERS-04": [("export", ""), ("call", r"^cortetsu-center sync "), ("qml", "modules/center/sections/SyncSection.qml")],
}
# What an integration needs from another one: with that one off it is off too.
NEEDS = {"INT-PROD-02": "INT-PROD-01", "INT-DEV-06": "INT-DEV-07", "INT-PERS-03": "INT-INFO-01", "INT-INFO-02": "INT-INFO-01"}

# The section of the Center each one is in, from its own table.
SECTION = {identifier: section for section, ids in re.findall(
    r'\{ id: "(\w+)".*?ids: \[(.*?)\]', (ROOT / "modules/center/CenterNav.js").read_text(encoding="utf-8"))
    for identifier in re.findall(r"INT-\w+-\d+", ids)}

# Authorized, not justified: what its code would have to name.
ABSENT = {
    "INT-PROD-03": r"googleapis\.com/(drive|upload)|drive\.google|\brclone\b",
    "INT-GAME-01": r"steamcommunity\.com/openid|IPlayerService|ISteamUser\b|GetOwnedGames",
    "INT-GAME-02": r"steamgriddb",
    "INT-GAME-03": r"protondb",
    "INT-GAME-04": r"isthereanydeal",
    "INT-GAME-05": r"monkeytype",
    "INT-DISP-01": r"kde-?connect",
    "INT-DISP-02": r"\bscrcpy\b|\badb\b",
    "INT-DISP-03": r"localsend",
    "INT-DISP-04": r"\bsyncthing\b",
    "INT-DISP-06": r"home[ -]?assistant|\bhass\b",
    "INT-SEG-01": r"bitwarden|\brbw\b",
    "INT-SEG-02": r"kwallet",
    "INT-SEG-03": r"\bhandy\b",
}
# Mentions that are not code of an integration, with the reason.
ABSENT_ALLOWED = {
    ("INT-DISP-04", "cortetsu/bin/cortetsu-config-sync"): "a comment: the user may move the file with it",
    ("INT-DISP-06", "cortetsu/data/emojis.txt"): "the name of a glyph",
    ("INT-SEG-03", "cortetsu/data/emojis.txt"): "the name of an emoji",
    ("INT-SEG-01", "dotfiles/home/.config/hypr/hyprland/execs.lua"): "a window size rule, like the other apps'",
}

MAIN = r"""import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "modules"
import "modules/calendar" as Calendar
import "modules/center" as Center
import "modules/center/CenterNav.js" as CenterNav
import "modules/dashboard"
import "modules/desktop"
import "modules/settings"
import "modules/settings/sections"
import "modules/wallpaper"
import "services"

ShellRoot {
    id: root
    readonly property string mode: Quickshell.env("INTEGRATIONS_MODE")
    readonly property var screenState: ShellState.forScreen(Quickshell.screens[0])
    property int step: 0
    property var seen: ({})

    // What a user reads: every visible name, text and row.
    function walk(item): void {
        if (!item || !item.visible)
            return;
        if (item.objectName)
            seen[`#${item.objectName}`] = true;
        if (typeof item.text === "string" && item.text)
            seen[item.text] = true;
        for (const key of ["title", "detail", "value"])
            if (typeof item[key] === "string" && item[key])
                seen[item[key]] = true;
        for (const child of item.children ?? [])
            walk(child);
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const hit = find(child, name); if (hit) return hit; }
        return null;
    }
    function says(item, text): bool {
        return !!item?.visible && (item.text === text || Array.from(item.children ?? []).some(child => says(child, text)));
    }
    function snapshot(): void {
        for (const page of pages.children)
            walk(page);
        if (dash.tabs.some(tab => tab.label === "Clima"))
            seen["Clima (pestaña)"] = true;
        if (says(calendar, "Google Tasks"))
            seen["Google Tasks (chip)"] = true;
    }

    ServiceLoader {}
    SettingsContext { id: settings; screen: null; screenState: root.screenState }

    Window {
        id: window
        width: 1500; height: 1000; visible: true
        Item {
            id: pages
            anchors.fill: parent
            Dash { id: dash; width: 1200; height: 700; facePicker: null; screenState: root.screenState }
            Calendar.Content { id: calendar; width: 900; height: 660; screenState: root.screenState }
            SteamLibrary { id: orbital; width: 1500; height: 900; initialMonitor: "eDP-1" }
            Repeater {
                model: DesktopWidgets.idsFor(Quickshell.screens[0]?.name ?? "")
                DesktopWidget { required property string modelData; item: DesktopWidgets.entry(modelData); live: true }
            }
            UpdatesSection { id: updates; width: 900 }
            NotificationsSection { width: 900; context: settings }
            WeatherSection { width: 900 }
            WallpaperSection { width: 900; context: settings }
            DashboardSection { width: 900; context: settings }
            IntegrationsList { width: 900 }
            Center.Content { id: center; width: 1500; height: 900; screenState: root.screenState }
        }
    }
    // Every section of the Center, one after the other, as long as the test.
    property int visits: 0
    Timer {
        interval: 420; repeat: true; triggeredOnStart: true; running: CortetsuConfig.loaded
        property int stayed: 0
        onTriggered: {
            // A section stays until its answers are in: the map asks for its
            // tiles only once the forecast is there, and has been still a while.
            const here = CenterNav.all()[(root.visits - 1) % CenterNav.all().length]?.id, least = here === "weather" ? 3 : 1;
            if (root.visits > 0 && ++stayed < (Requests.pending.length > 0 ? 8 : least))
                return;
            stayed = 0;
            const all = CenterNav.all(), section = all[root.visits++ % all.length].id; center.go(section === "aur" ? { section, tab: "installed" } : { section });
        }
    }

    // Everything a user could press that reaches an integration.
    readonly property var actions: [
        () => { VPN.connected; root.screenState.dashboard = true; root.screenState.cortetsuState.setRetained("calendar", true); },
        () => { updates.check(); orbital.tab = "workshop"; },
        () => { dash.select(1); orbital.tab = "discover"; },
        () => { dash.select(2); orbital.tab = "wallhaven"; const row = find(updates, "advisory"); if (row) row.clicked(); },
        () => { dash.select(3); VPN.connect(); SystemUpgrade.start(true); },
        () => { dash.select(0); VPN.checkStatus(); },
        () => {}
    ]
    readonly property var switchedOff: [
        () => { marker.running = true; root.seen = {}; CortetsuConfig.enabledIntegrations = []; },
        () => { orbital.tab = "wallhaven"; updates.check(); },
        () => {}, () => {}, () => {}
    ]
    Process { id: marker; command: ["integrations-off"] }
    // Off and on again in the same visit.
    readonly property var again: [
        () => { root.kept = Array.from(CortetsuConfig.enabledIntegrations); CortetsuConfig.enabledIntegrations = []; },
        () => { root.seen = {}; CortetsuConfig.enabledIntegrations = root.kept; },
        () => { orbital.tab = "workshop"; }, () => { orbital.tab = "wallhaven"; }, () => {}
    ]
    property var kept: []
    readonly property var plan: mode === "switch" ? actions.concat(switchedOff) : mode === "again" ? actions.concat(again) : actions

    Timer {
        interval: 450; repeat: true; running: CortetsuConfig.loaded
        onTriggered: {
            if (root.step >= root.plan.length && root.visits <= CenterNav.all().length)
                return;
            if (root.step < root.plan.length) {
                // Right after the switch the pages are still emptying.
                if (root.mode !== "switch" || root.step < root.actions.length || root.step > root.actions.length + 2)
                    root.snapshot();
                root.plan[root.step++]();
                return;
            }
            root.snapshot();
            if (Requests.pending.length > 0)
                console.log("INTEGRATIONS_PENDING", Requests.pending.length);
            console.log(`INTEGRATIONS_SEEN ${JSON.stringify(Object.keys(root.seen))} END_SEEN`);
            Qt.quit();
        }
    }
}
"""

WALLPAPERS = """pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
Singleton {
    property string actualCurrent: "/fondos/otro.png"
    property string applyStatus: "idle"
    property string applyStatusPath: ""
    property string applyError: ""
    property bool applying: false
    property string wallsdir: "/fondos"
    property var rotation: ({ enabled: false, reason: "", progress: { seen: 0, total: 0 } })
    property var choice: ({ path: "", by: "", sky: "", at: 0 })
    property bool choiceLoaded: true
    readonly property string chosenBy: "person"
    property var lists: ({ labels: {}, excluded: [] })
    property bool listsWritable: true
    readonly property var listOptions: [""]
    function listLabel(id) { return id || "Toda la carpeta"; }
    function labelsOf(path) { return []; }
    function isExcluded(path) { return false; }
    function setLabels(path, names) {}
    function setExcluded(path, on) {}
    function markSky(sky) { choice = Object.assign({}, choice, { sky }); }
    function forgetChoice() { choice = { path: "", by: "", sky: "", at: 0 }; }
    property var list: [{ path: "/fondos/clima/despejado/sol.png", name: "sol.png", relativePath: "clima/despejado/sol.png" }]
    property Process log: Process {}
    function reload(): void {}
    function apply(path: string, by = "", sky = ""): bool { log.command = ["wallpaper", path]; log.running = true; markSky(sky); return true; }
}
"""

ORBITAL = (REPO / "scripts/features/bench-orbital-library.py").read_text().split('ORBITAL = """', 1)[1].split('"""', 1)[0]
ORBITAL = ORBITAL.replace("@ORBITAL_QUALITY_API@", ORBITAL_QUALITY_API).replace(
    "property bool available: true", "property bool available: true\n    readonly property bool anyRunning: false\n    property bool locked: false")

FORECAST = {"current": {"temperature_2m": 21, "apparent_temperature": 22, "relative_humidity_2m": 60, "wind_speed_10m": 5,
                        "is_day": 1, "weather_code": 1},
            "daily": {"time": ["2026-12-24"], "temperature_2m_max": [24], "temperature_2m_min": [18], "weather_code": [1],
                      "sunrise": ["2026-12-24T05:30"], "sunset": ["2026-12-24T17:30"]},
            "hourly": {"time": ["2026-12-24T12:00"], "temperature_2m": [21], "precipitation_probability": [0], "weather_code": [1]}}
PLACE = {"features": [{"properties": {"geocoding": {"city": "Ciudad de prueba"}}}],
         "address": {"city": "Ciudad de prueba"}, "name": "Ciudad de prueba"}
ADVISORY = {"advisories": [{"avg": "AVG-1", "severity": "High", "type": "x", "fixed": "", "packages": [
    {"name": "linux", "installed": "1", "upgradeable": False}], "cves": [{"id": "CVE-2026-1", "summary": ""}]}],
    "checked_ms": 1, "stale": False, "error": ""}
EVENTS = {"calendars": [{"calendarId": "personal", "calendarName": "Personal", "primary": True, "calendarColor": "#4f8cff"}], "tasksStatus": "ok"}

FAKES = {
    "curl": f"""case "$*" in
*forecast*) echo '{json.dumps(FORECAST)}' ;;
*nominatim*) echo '{json.dumps(PLACE)}' ;;
*) echo '{{}}' ;; esac""",
    "cortetsu-github": """echo '{"unread":3,"error":""}'""",
    "cortetsu-vercel": """echo '{"failed":2,"error":""}'""",
    "cortetsu-arch-news": """echo '{"news":[{"title":"Noticia de prueba","date":"2026-12-20T00:00:00Z","link":"https://archlinux.org/news/x/","unread":true}],"lastUpgrade":"2026-12-01T00:00:00Z","error":""}'""",
    "cortetsu-system-updates": """echo '{"repo":[],"aur":[],"flatpak":[],"repoError":"","aurError":"","flatpakError":"","hasYay":true,"hasFlatpak":true}'""",
    "cortetsu-system-update": f"""case "$1" in
setup-state) echo '{{"ready":false,"installed":false,"self":"/fake/self"}}' ;;
plan) echo '{{"packages":[],"download":0,"error":""}}' ;;
history) echo '{{"transactions":[],"error":""}}' ;;
advisories) echo '{json.dumps(ADVISORY)}' ;;
cves) echo '{{"summaries":{{"CVE-2026-1":"Resumen de OSV"}}}}' ;; esac""",
    "cortetsu-scheme": "echo '{}'",
    "warp-cli": "echo 'Status update: Disconnected'", "tailscale": "echo '{}'",
    "wallpaper": ":", "integrations-off": ":", "pkexec": ":", "gh": ":", "vercel": ":", "wget": ":", "xdg-open": ":",
    "notify-send": ":", "systemctl": "exit 1", "pacman": ":", "hyprctl": ":",
}
HELPERS = {"cortetsu-calendar": """echo '{"status":"ok"}'""",
           "cortetsu-center": """case "$1" in
weather) echo '{"schema":1,"ok":true,"fetchedAt":0,"stale":false,"error":null,"data":{"place":"x","lat":10,"lon":-84,"current":{"temp":21,"feels":21,"code":1,"isDay":true,"wind":1,"humidity":1},"hourly":[],"daily":[]}}' ;;
*) echo '{"schema":1,"ok":false,"fetchedAt":0,"stale":false,"data":null,"error":{"code":"failed","message":"prueba","next":null}}' ;; esac""",
           "cortetsu-orbital": """case "$1" in catalog) echo '{"entries":[],"assets":[],"errors":[]}' ;; esac"""}
# With everything off only these may run: local readings of this computer.
LOCAL = re.compile(r"^(cortetsu-system-update (setup-state|plan|history)|cortetsu-system-updates .*--skip-aur"
                   r"|cortetsu-orbital catalog|cortetsu-scheme |systemctl |pacman |hyprctl |notify-send .*Modo juego|pkexec /fake/self install all no-aur$|integrations-off)")
BAITS = {".config/cortetsu": ["calendar-auth.json", "calendar-client.json", "calendar-selection.json"],
         ".config/gh": ["hosts.yml"], ".local/share/com.vercel.cli": ["auth.json"],
         ".cache/cortetsu": ["calendar-events.json", "cities.json"]}


class Opened:
    """The names opened under some folders, from the kernel (inotify IN_OPEN)."""

    def __init__(self, folders):
        self.libc = ctypes.CDLL(None, use_errno=True)
        self.fd = self.libc.inotify_init1(os.O_NONBLOCK)
        assert self.fd >= 0, "inotify"
        for folder in folders:
            assert self.libc.inotify_add_watch(self.fd, str(folder).encode(), 0x20) >= 0, folder

    def names(self):
        found = set()
        while True:
            try:
                data = os.read(self.fd, 1 << 16)
            except BlockingIOError:
                break
            at = 0
            while at < len(data):
                length = struct.unpack_from("iIII", data, at)[3]
                found.add(data[at + 16:at + 16 + length].rstrip(b"\0").decode())
                at += 16 + length
        os.close(self.fd)
        return found


def script(path: Path, body: str) -> None:
    path.write_text(f'#!/bin/sh\necho "{path.name} $*" >> "$INTEGRATIONS_LOG"\n{body}\n', encoding="utf-8")
    path.chmod(0o755)


def build(folder: Path) -> None:
    for name in ("modules", "components", "utils", "services", "theme", "assets"):
        shutil.copytree(ROOT / name, folder / name)
    doubles = {k: v for k, v in STUBS.items() if k not in ("services/Requests.qml", "modules/CortetsuWallpapers.qml")}
    doubles |= {"modules/CortetsuWallpapers.qml": WALLPAPERS, "services/Orbital.qml": ORBITAL}
    for relative, text in doubles.items():
        (folder / relative).write_text(text, encoding="utf-8")
    # Loaded by file:, as an installed generation is: Qt then keeps one
    # compiled file for each QML it compiled, and needs the singletons named.
    for directory in {path.parent for path in folder.rglob("*.qml")}:
        (directory / "qmldir").write_text("".join(
            f"{'singleton ' if re.search('^pragma Singleton', path.read_text(encoding='utf-8'), re.M) else ''}{path.stem} 1.0 {path.name}\n"
            for path in sorted(directory.glob("*.qml")) if path.name[0].isupper()))
    (folder / "main.qml").write_text(MAIN, encoding="utf-8")
    (folder / "shell.qml").write_text('import QtQuick\nimport Quickshell\nShellRoot { Loader { id: main; source: "file://" + Quickshell.shellPath("main.qml") }\n'
        '    Timer { interval: 100; running: main.status === Loader.Error; onTriggered: Qt.quit() } }\n')


def run(folder: Path, label: str, enabled: list, *, vpn: str = "warp", mode: str = "", fakes: dict = {}, tasks: str = "ok") -> dict:
    home = folder / f"home-{label}"
    local, runtime = home / ".local/bin", home / "runtime"
    for path in (local, runtime, home / ".local/state", home / "bin"):
        path.mkdir(parents=True)
    runtime.chmod(0o700)
    for where, names in BAITS.items():
        (home / where).mkdir(parents=True, exist_ok=True)
        for name in names:
            (home / where / name).write_text("{}")
    today = datetime.date.today()
    (home / ".cache/cortetsu/calendar-events.json").write_text(json.dumps(EVENTS | {"tasksStatus": tasks, "events": [
        {"id": "1", "title": "Evento de prueba", "calendarId": "personal", "calendarName": "Personal", "location": "", "allDay": True,
         "start": today.isoformat(), "end": (today + datetime.timedelta(1)).isoformat()},
        # Left by a sync from when Google Tasks was on.
        {"id": "2", "kind": "task", "title": "Tarea de prueba", "calendarId": "personal", "calendarName": "Personal", "location": "", "allDay": True,
         "start": today.isoformat(), "end": (today + datetime.timedelta(1)).isoformat()}]}))
    (home / ".config/cortetsu/calendar-selection.json").write_text('{"enabled":["personal"]}')
    (home / ".config/cortetsu/preferences.json").write_text(json.dumps({
        "schema": 1, "integrationsRevision": 2, "enabledIntegrations": enabled, "weatherLocation": "10.0,-84.0",
        "vpn": {"providers": [{"id": "it", "name": vpn, "displayName": vpn}], "selectedProvider": "it"},
        "desktopWidgets": [{"id": "w1", "type": "weather", "screen": "", "x": 0, "y": 0, "size": "m"}]}))
    for name, body in (FAKES | fakes).items():
        script(home / "bin" / name, body)
    for name, body in HELPERS.items() if not fakes else (HELPERS | {name: fakes[name] for name in HELPERS if name in fakes}).items():
        script(local / name, body)
    log = home / "calls.log"
    log.touch()
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "XDG_RUNTIME_DIR": str(runtime),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state"), "XDG_DATA_HOME": str(home / ".local/share"),
           "PATH": f"{home / 'bin'}:{os.environ['PATH']}", "INTEGRATIONS_LOG": str(log), "INTEGRATIONS_MODE": mode,
           "QML_DISK_CACHE": "qmlc-read,qmlc-write", "QS_DISABLE_CRASH_HANDLER": "1", "LANG": "es_CR.UTF-8"}
    for name in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
        env.pop(name, None)
    opened = Opened([home / where for where in BAITS])
    process = subprocess.Popen(["quickshell", "-p", str(folder / "shell.qml")], env=env, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True)
    try:
        output = process.communicate(timeout=30)[0]
    except subprocess.TimeoutExpired:
        process.kill()
        output = process.communicate()[0]
    match = re.search(r"INTEGRATIONS_SEEN (\[.*?\]) END_SEEN", output, re.S)
    assert match, f"{label}: the scenario did not finish\n{output[-4000:]}"
    # If the minute changes while the shell is closing, its clock tells it to bindings that are already gone.
    output = output[:match.end()] + re.sub(r"[^\n]*services/Time\.qml\[\d+:\d+\]: Unable to assign \[undefined\][^\n]*", "", output[match.end():])
    for marker in ("TypeError", "SyntaxError", "ReferenceError", "is not a type", "Binding loop", "Unable to assign"):
        assert marker not in output, f"{label}: " + "\n".join(line for line in output.splitlines() if marker in line)
    export = subprocess.run([str(ROOT / "bin/cortetsu-config-sync"), "export", str(home / "bundle.json")], env=env,
                            capture_output=True, text=True)
    # 4 is "off"; any other failure (no jq, say) would pass for it.
    assert export.returncode in (0, 4), f"{label}: export ended with {export.returncode}: {export.stderr}"
    return {"calls": log.read_text().splitlines(), "open": opened.names(), "ui": set(json.loads(match[1])), "pending": "INTEGRATIONS_PENDING" in output,
            "qml": {path.stem for path in (home / ".cache").rglob("*.qmlc")}, "folder": folder,
            "export": export.returncode == 0 and (home / "bundle.json").exists()}


def left(trace: tuple, seen: dict) -> bool:
    kind, what = trace
    if kind == "call":
        return any(re.search(what, call) for call in seen["calls"])
    if kind == "qml":
        assert (ROOT / what).is_file(), what
        return hashlib.sha1(str(seen["folder"] / what).encode()).hexdigest() in seen["qml"]
    if kind == "ui":
        return any(text == what or (what[0] != "#" and what in text) for text in seen["ui"])
    return seen[kind] if kind == "export" else what in seen["open"]


def check_absent() -> None:
    """The ones without a justification: nothing that ships names them."""
    places = ["cortetsu", "config", "dotfiles", "packages", "profiles", "scripts/cortetsu"]
    listed = subprocess.run(["git", "-c", "safe.directory=*", "-C", str(REPO), "ls-files", "-co", "--exclude-standard", *places],
                            capture_output=True, text=True)
    # Inside a realm the tree is there but its Git directory is not.
    files = [REPO / name for name in listed.stdout.splitlines()] if listed.returncode == 0 else [
        path for place in places for path in ([REPO / place] if (REPO / place).is_file() else (REPO / place).rglob("*"))
        if "target" not in path.relative_to(REPO).parts]
    texts = {}
    for path in files:
        relative = str(path.relative_to(REPO))
        if path.is_file() and "/tests/" not in relative:
            data = path.read_bytes()
            # Git's rule for text. The bytes of a picture spell any three
            # letters sooner or later: a texture "named" rbw.
            if b"\0" not in data[:8000]:
                texts[relative] = data.decode("utf-8", errors="ignore")
    assert len(texts) > 500, "the list of shipped files is not the tree"
    for identifier, pattern in ABSENT.items():
        search = re.compile(f"{identifier}|{pattern}", re.I)
        hits = [name for name, text in texts.items() if search.search(text) and (identifier, name) not in ABSENT_ALLOWED]
        assert not hits, f"{identifier} is not implemented but is named in {hits}"


def check_again(folder: Path) -> None:
    seen = run(folder, "again", list(CASES), mode="again")
    for text in ("#workshopGrid", "#wallhavenSearch", "#weTab-workshop", "Clima (pestaña)", "#advisoriesSummary"):
        assert left(("ui", text), seen), f"{text} does not come back when turned on again\n{sorted(seen['ui'])}"


def check_vpn_stopped(folder: Path) -> None:
    """`tailscale up` waits for a login: turning it off must not leave it there."""
    seen = run(folder, "switch-vpn", list(CASES), vpn="tailscale", mode="switch", fakes={"tailscale": """case "$1" in
up) trap 'echo tailscale-stopped >> "$INTEGRATIONS_LOG"; exit 1' TERM; sleep 25 & wait ;; *) echo '{}' ;; esac"""})
    calls = seen["calls"]
    assert "tailscale up" in calls, "control: the connection was not started\n" + "\n".join(calls)
    # The check of the updates comes one step after the switch; closing the shell would stop it too, but later.
    later = next(i for i, call in enumerate(calls) if call.startswith("cortetsu-system-updates") and "--skip-aur" in call)
    assert "tailscale-stopped" in calls[:later], "tailscale up outlives its integration\n" + "\n".join(calls)


CONFIG_SHELL = """import QtQuick
import Quickshell
import "modules"
ShellRoot {
    Timer { interval: 60; repeat: true; running: true; onTriggered: if (CortetsuConfig.loaded) {
        console.log(`INTEGRATIONS_ON ${JSON.stringify(CortetsuConfig.enabledIntegrations)} END_ON`);
        console.log(`INTEGRATIONS_WORKING ${JSON.stringify(CortetsuConfig.enabledIntegrations.filter(id => CortetsuConfig.integrationEnabled(id)))} END_WORKING`);
        Qt.quit(); } }
}
"""


def check_defaults(folder: Path) -> None:
    """What a new installation, an update and a chosen list start with."""
    (folder / "config.qml").write_text(CONFIG_SHELL)
    native = ["INT-DEV-05", "INT-DEV-06", "INT-DEV-07", "INT-INFO-01", "INT-INFO-02", "INT-PERS-02", "INT-PROD-01"]
    for label, saved, expected in (
            ("new", None, []),
            # Before the switches these worked without one: an update keeps
            # them and adds nothing that was off.
            ("old", {"schema": 1, "enabledIntegrations": ["INT-DEV-01"]}, ["INT-DEV-01", *native]),
            ("old-vpn", {"schema": 1, "vpn": {"providers": [{"id": "w", "name": "warp"}]}}, ["INT-DEV-03", *native]),
            ("chosen", {"schema": 1, "integrationsRevision": 2, "enabledIntegrations": []}, []),
            # Theirs is on and the one they need is not: nothing works.
            ("orphans", {"schema": 1, "integrationsRevision": 2, "enabledIntegrations": list(NEEDS)}, list(NEEDS)),
            ("chosen-one", {"schema": 1, "integrationsRevision": 2, "enabledIntegrations": ["INT-DEV-02"]}, ["INT-DEV-02"])):
        home = folder / f"config-{label}"
        (home / ".config/cortetsu").mkdir(parents=True)
        (home / "run").mkdir(mode=0o700)
        if saved is not None:
            (home / ".config/cortetsu/preferences.json").write_text(json.dumps(saved))
        env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "XDG_RUNTIME_DIR": str(home / "run"),
               "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
               "XDG_STATE_HOME": str(home / "state"), "QS_DISABLE_CRASH_HANDLER": "1"}
        env.pop("WAYLAND_DISPLAY", None)
        output = subprocess.run(["quickshell", "-p", str(folder / "config.qml")], env=env, capture_output=True, text=True, timeout=30)
        match = re.search(r"INTEGRATIONS_ON (\[.*?\]) END_ON", output.stdout + output.stderr)
        assert match, output.stdout + output.stderr
        assert sorted(json.loads(match[1])) == sorted(expected), f"{label}: {match[1]}, expected {expected}"
        working = json.loads(re.search(r"INTEGRATIONS_WORKING (\[.*?\]) END_WORKING", output.stdout + output.stderr)[1])
        assert sorted(working) == ([] if label == "orphans" else sorted(expected)), f"{label}: these work: {working}"


def check_case(folder: Path, identifier: str) -> None:
    others = [one for one in CASES if one != identifier]
    seen = run(folder, identifier, others, vpn="tailscale" if identifier == "INT-DISP-05" else "warp")
    # The ones that need it are off with it; the rest of the page still works.
    for one in [identifier] + [child for child, parent in NEEDS.items() if parent == identifier]:
        for trace in CASES[one]:
            assert not left(trace, seen), f"{identifier} is off and {one} still leaves {trace}\n" + "\n".join(seen["calls"])


def check_all_on(folder: Path) -> None:
    warp, tailscale = run(folder, "on", list(CASES)), run(folder, "on-tailscale", list(CASES), vpn="tailscale")
    for identifier, traces in CASES.items():
        for trace in traces:
            seen = tailscale if identifier == "INT-DISP-05" else warp
            assert left(trace, seen), f"control: {identifier} is on and {trace} was not seen\n" + "\n".join(seen["calls"]) + f"\n{sorted(seen['ui'])}\n{seen['open']}"


def check_all_off(folder: Path) -> None:
    for vpn in ("warp", "tailscale"):
        seen = run(folder, f"off-{vpn}", [], vpn=vpn)
        for identifier, traces in CASES.items():
            for trace in traces:
                assert not left(trace, seen), f"all off and {identifier} leaves {trace}"
        extra = [call for call in seen["calls"] if not LOCAL.search(call)]
        assert not extra, f"all off and these ran: {extra}"
        credentials = {name for names in BAITS.values() for name in names} & seen["open"]
        assert not credentials, f"all off and these were opened: {credentials}"
        # What is left of each one is the way to where it is turned on.
        for identifier in CASES:
            place = "#wallhavenOff" if identifier == "INT-PERS-01" else f"#integration-{SECTION[identifier]}"
            assert place in seen["ui"], f"{identifier} is off and cannot be turned on: no {place}"


def check_failures(folder: Path) -> None:
    """A service that fails says so where its answer would be."""
    seen = run(folder, "failures", list(CASES), tasks="scope_missing", fakes={
        "cortetsu-github": """echo '{"unread":0,"announced":0,"error":"Fallo de GitHub"}'""",
        "cortetsu-vercel": """echo '{"failed":0,"announced":0,"error":"Fallo de Vercel"}'""",
        "cortetsu-arch-news": """echo '{"news":[],"lastUpgrade":"","error":"Fallo de las noticias"}'""",
        "cortetsu-orbital": """case "$1" in catalog) echo '{"entries":[],"assets":[],"errors":[]}' ;;
wallhaven) echo '{"event":"error","code":"busy","message":"Fallo de Wallhaven"}' ;; esac"""})
    for text in ("No se pudo consultar", "Fallo de GitHub", "Fallo de Vercel", "Fallo de las noticias", "Fallo de Wallhaven",
                 "Autorizar Google Tasks"):
        assert left(("ui", text), seen), f"a failure is not shown: {text}\n{sorted(seen['ui'])}"


def check_switched_off(folder: Path) -> None:
    seen = run(folder, "switch", list(CASES), mode="switch")
    at = next(i for i, call in enumerate(seen["calls"]) if call.startswith("integrations-off"))
    extra = [call for call in seen["calls"][at + 1:] if not LOCAL.search(call)]
    assert not extra, f"after turning everything off these ran: {extra}"
    for identifier, traces in CASES.items():
        for trace in traces:
            assert trace[0] != "ui" or not left(trace, seen), f"{identifier} was turned off and {trace} is still shown"


def main() -> None:
    rows = {row["id"]: row["estado"] for row in csv.DictReader(REGISTRY.open()) if row["autorizacion"] == "AUTHORIZED"}
    assert len(rows) == 30 and set(rows) == set(CASES) | set(ABSENT), "every authorized integration needs its case here"
    assert {one for one, state in rows.items() if state == "AUTHORIZED_NOT_JUSTIFIED"} == set(ABSENT)
    chosen = sys.argv[1:] or list(CASES)
    check_absent()
    with tempfile.TemporaryDirectory(prefix="cortetsu-integrations-") as temporary:
        folder = Path(temporary)
        build(folder)
        jobs = [(check_all_on,), (check_all_off,), (check_switched_off,), (check_failures,), (check_defaults,),
                (check_again,), (check_vpn_stopped,)] + [(check_case, one) for one in chosen]
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            futures = {pool.submit(job[0], folder, *job[1:]): job for job in jobs}
            failed = [f"{futures[one][0].__name__} {futures[one][1:]}: {one.exception()}" for one in futures if one.exception()]
    if failed:
        sys.exit("\n\n".join(["FAIL: integrations"] + failed))
    print(f"PASS: {len(chosen)} integrations do nothing while off, {len(ABSENT)} have no code, and nothing turns on by itself")


if __name__ == "__main__":
    main()
