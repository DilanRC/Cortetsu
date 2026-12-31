"""Temporary runtime tree and service doubles for the Settings runtime tests.

The real Settings QML, the real preferences store, the real scheme service and
the real `cortetsu-scheme` run inside Quickshell. Only the services that talk
to the machine (NetworkManager, BlueZ, PipeWire, UPower, backlight, Hyprland)
are replaced, so a test can put each one in any state and never touches the
host.
"""
import json
import fcntl
import os
import shlex
import shutil
import subprocess
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"

# The real ones open a layer-shell window, which a plain Qt platform lacks.
IDLE = """pragma Singleton
import QtQuick
QtObject { property bool enabled: false; property bool isEnabled: false }
"""

WIFI = """pragma Singleton
import QtQuick

// NetworkManager double. A change stays pending until the test settles it.
QtObject {
    id: root
    property bool wifiEnabled: true
    property bool hardwareEnabled: true
    property var wifiDevice: ({ name: "wlan0" })
    property var networks: [
        { name: "Casa", connected: true, signalStrength: 82, security: 3, known: true, device: { name: "wlan0" } },
        { name: "Vecinos", connected: false, signalStrength: 41, security: 3, known: false, device: { name: "wlan0" } }
    ]
    readonly property var activeNetwork: wifiEnabled ? (networks.find(network => network.connected) || null) : null
    readonly property var active: activeNetwork ? ({ ssid: activeNetwork.name, strength: activeNetwork.signalStrength }) : null
    property var activeEthernet: null
    property bool connecting: false
    property bool scanning: false
    property string connectivity: "full"
    property var profiles: [{ uuid: "11111111-1111-4111-8111-111111111111", name: "Casa", ssid: "Casa", type: "802-11-wireless", autoconnect: true, interface: "" }]
    property var details: ({ wlan0: { uuid: "11111111-1111-4111-8111-111111111111", address: "192.168.0.2", gateway: "192.168.0.1", dns: ["1.1.1.1"] } })
    property string detailsState: "ready"
    property string metadataError: ""
    property var operation: ({ id: 0, kind: "", target: ({}), state: "idle", lastError: "", lastErrorCode: "", retryable: false })
    property var operationNetwork: null
    property bool pendingEnabled: false
    readonly property bool busy: ["connecting", "disconnecting", "forgetting", "changing"].includes(operation.state)

    function strengthPercent(raw) { return raw; }
    function setScanOwner(owner, enabled) {}
    function refresh() {}
    function refreshDetails(device) {}
    function refreshProfiles() {}
    function connectNetwork(network, password, profile) { joined = joined.concat([{ name: network.name, password: password }]); }
    function disconnectNetwork(network) {}
    property var forgotten: []
    property var joined: []
    function forgetProfile(uuid) { forgotten = forgotten.concat([uuid]); }
    function setAutoconnect(uuid, enabled) {}
    function setEnabled(enabled) {
        pendingEnabled = enabled;
        operation = { id: operation.id + 1, kind: "enable", target: { enabled: enabled }, state: "changing", lastError: "", lastErrorCode: "", retryable: false };
    }
    // Test control: the radio answers, with success or with a failure.
    function settle(ok) {
        if (ok)
            wifiEnabled = pendingEnabled;
        operation = Object.assign({}, operation, ok
            ? { state: "idle" }
            : { state: "failed", lastError: "NetworkManager rechazó el cambio", lastErrorCode: "nm", retryable: true });
    }
}
"""

BLUETOOTH = """pragma Singleton
import QtQuick

// BlueZ double. `available` removes the adapter, as on a machine without one.
QtObject {
    id: root
    property bool available: true
    property bool enabled: true
    property bool discovering: enabled && Object.keys(scanOwners).length > 0
    property var scanOwners: ({})
    readonly property var adapter: available ? adapterObject : null
    readonly property var adapters: available ? [adapterObject] : []
    readonly property QtObject adapterObject: QtObject {
        property string dbusPath: "/org/bluez/hci0"
        property string name: "stelar"
        property string adapterId: "hci0"
        property bool discoverable: false
    }
    property var allDevices: [
        { name: "Auriculares", address: "A0:5A:5F:74:12:C6", icon: "audio-headphones", connected: true, paired: true, bonded: true,
          trusted: true, blocked: false, batteryAvailable: true, battery: 0.82, dbusPath: "/org/bluez/hci0/dev_A0", adapter: adapterObject },
        { name: "Teclado", address: "12:11:B7:DC:06:70", icon: "input-keyboard", connected: false, paired: true, bonded: true,
          trusted: false, blocked: false, batteryAvailable: false, battery: 0, dbusPath: "/org/bluez/hci0/dev_12", adapter: adapterObject },
        { name: "Mando inalámbrico", address: "5C:BA:37:01:9E:44", icon: "input-gaming", connected: false, paired: false, bonded: false,
          trusted: false, blocked: false, batteryAvailable: false, battery: 0, dbusPath: "/org/bluez/hci0/dev_5C", adapter: adapterObject }
    ]
    readonly property var devices: available ? allDevices : []
    readonly property int connectedCount: allDevices.filter(device => device.connected).length
    readonly property string authenticationNotice: "Pulsa Emparejar con el dispositivo en modo de emparejamiento. Si pide un código o un PIN, Cortetsu lo pregunta en un diálogo."
    property var operation: ({ id: 0, kind: "", state: "idle", target: null, lastError: "", lastErrorCode: "", retryable: false })
    property var operationTarget: null
    property bool pendingEnabled: false
    readonly property bool busy: operation.state === "pending"

    function propertyValue(device, name) { return !!device?.[name]; }
    function setScanOwner(owner, active) {
        const next = Object.assign({}, scanOwners);
        if (active) next[owner] = true; else delete next[owner];
        scanOwners = next;
    }
    function begin(kind, target) {
        operationTarget = target;
        operation = { id: operation.id + 1, kind: kind, state: "pending", target: target, lastError: "", lastErrorCode: "", retryable: false };
    }
    function selectAdapter(value) {}
    function connectDevice(device) { begin("connect", device); }
    function disconnectDevice(device) { begin("disconnect", device); }
    function pairDevice(device) { begin("pair", device); }
    function forgetDevice(device) { begin("forget", device); }
    function setTrusted(device, value) { begin("trusted", device); }
    function setBlocked(device, value) { begin("blocked", device); }
    function setDiscoverable(value) { begin("discoverable", adapter); }
    function cancelPair() { if (busy && operation.kind === "pair") operation = Object.assign({}, operation, { state: "cancelled" }); }
    function setEnabled(value) {
        pendingEnabled = value;
        begin("power", adapter);
    }
    function settle(ok) {
        if (ok && operation.kind === "power")
            enabled = pendingEnabled;
        operation = Object.assign({}, operation, ok
            ? { state: "succeeded" }
            : { state: "failed", lastError: "El adaptador no respondió", lastErrorCode: "timeout", retryable: true });
        operationTarget = null;
    }
}
"""

CONNECTIVITY = """pragma Singleton
import QtQuick
QtObject {
    readonly property var wifi: ConnectivityWifi
    readonly property var bluetooth: ConnectivityBluetooth
    readonly property string internetLabel: wifi.connectivity === "full" ? "Acceso a Internet" : "Internet sin comprobar"
    property bool portal: false
    property int opened: 0
    function openPortal(): void { opened += 1; }
}
"""

AUDIO = """pragma Singleton
import QtQuick

// PipeWire double. `available` removes every device, as with the service down.
QtObject {
    id: root
    property bool available: true
    readonly property QtObject speakers: QtObject {
        property int id: 41
        property string description: "Altavoces"
        property bool ready: true
        readonly property QtObject audio: QtObject { property bool muted: false; property real volume: 0.62 }
    }
    readonly property QtObject microphone: QtObject {
        property int id: 52
        property string description: "Micrófono interno"
        property bool ready: true
        readonly property QtObject audio: QtObject { property bool muted: false; property real volume: 0.5 }
    }
    readonly property var sink: available ? speakers : null
    readonly property var source: available ? microphone : null
    readonly property bool muted: !!sink?.audio?.muted
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool sourceMuted: !!source?.audio?.muted
    readonly property real sourceVolume: source?.audio?.volume ?? 0
    // Applications capturing from a microphone (the Hub's MIC indicator).
    property bool microphoneInUse: false
    property string microphoneUserNames: ""
    readonly property var sinks: available ? [speakers] : []
    readonly property var sources: available ? [microphone] : []
    property var streams: []

    function setVolume(value) { if (sink) sink.audio.volume = value; }
    function setSourceVolume(value) { if (source) source.audio.volume = value; }
    function setAudioSink(node) {}
    function setAudioSource(node) {}
    function setStreamVolume(node, value) {}
    function setStreamMuted(node, value) {}
    function getStreamVolume(node) { return 0; }
    function getStreamMuted(node) { return false; }
    function getStreamName(node) { return ""; }
    function nodeLabel(node) { return ""; }
    function streamTarget(stream) { return null; }
    function routeStream(stream, node) {}
}
"""

POWER = """pragma Singleton
import QtQuick
QtObject {
    property bool hasBattery: true
    readonly property bool available: hasBattery
    property bool laptopBattery: true
    property int percent: 86
    readonly property real value: percent / 100
    property bool charging: false
    property bool onBattery: true
    readonly property bool critical: hasBattery && onBattery && value <= 0.2
    property int timeToFull: 0
    property int timeToEmpty: 9000
}
"""

BRIGHTNESS = """pragma Singleton
import QtQuick
QtObject {
    id: root
    property bool available: true
    readonly property QtObject monitor: QtObject {
        property real brightness: 0.7
        function setBrightness(value) { brightness = value; }
    }
    function getMonitorForScreen(screen) { return available ? monitor : null; }
}
"""

HYPR = """pragma Singleton
import QtQuick
QtObject {
    property bool keyboardKnown: true
    property string kbLayout: "es"
    property string kbLayoutFull: "Español (Latinoamérica)"
    property bool capsLock: false
    property bool numLock: false
    readonly property var monitors: ({ values: [
        { name: "eDP-1", width: 1920, height: 1080, scale: 1, focused: true },
        { name: "HDMI-A-1", width: 1920, height: 1080, scale: 1, focused: false }
    ] })
    readonly property var workspaces: ({ values: [] })
}
"""

NOTIFICATIONS = """pragma Singleton
import QtQuick
QtObject {
    property int count: 3
    property var history: [{ id: "1", appName: "Prueba" }]
    property bool dnd: false
    function setDnd(value) { dnd = value; }
    function clear() { count = 0; }
    // services/Notifs.qml calls it when a helper on PATH takes the save.
    function adopt(digest, total) {}
}
"""

REQUESTS = """pragma Singleton
import QtQml
import Quickshell
Singleton {
    id: root
    property var requested: []
    // Answers at once, so there is never anything to cancel.
    function cancel(group) {}
    function get(url, onSuccess, onError, headers = {}, group = "") {
        requested = [...requested, url];
        let payload = {};
        if (url.includes("geocoding-api.open-meteo.com"))
            payload = { results: [{ name: "Lima", latitude: -12.0464, longitude: -77.0428 }] };
        else if (url.includes("api.open-meteo.com/v1/forecast"))
            payload = { current: { temperature_2m: 21, apparent_temperature: 22, relative_humidity_2m: 60,
                    wind_speed_10m: 5, is_day: 1, weather_code: 1 },
                daily: { time: ["2026-11-06"], temperature_2m_max: [24], temperature_2m_min: [18],
                    weather_code: [1], sunrise: ["2026-11-06T05:30"], sunset: ["2026-11-06T17:30"] },
                hourly: { time: [new Date().toISOString().slice(0, 16)], temperature_2m: [21],
                    precipitation_probability: [0], weather_code: [1] } };
        else if (url.includes("nominatim.openstreetmap.org"))
            payload = { features: [] };
        Qt.callLater(() => onSuccess?.(JSON.stringify(payload), { statusCode: 200, headers: {} }));
    }
}
"""

WALLPAPERS = """pragma Singleton
import QtQuick
QtObject {
    property string actualCurrent: "/home/prueba/Fondos/montaña.png"
    property string applyStatus: "idle"
    property string applyStatusPath: ""
    property string applyError: ""
    // The rotation as Settings reads it: off, nothing waiting, no round yet.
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
}
"""

NVIBRANT = """pragma Singleton
import QtQuick
// nVibrant double: the external HDMI output is on the NVIDIA GPU; a saved
// value exists but nothing confirmed it in this boot.
QtObject {
    readonly property int minimum: -1024
    readonly property int maximum: 1023
    property bool available: true
    property string connector: "HDMI-A-1"
    property bool known: false
    property int value: 0
    property bool desiredKnown: true
    property int desired: 256
    property string driver: "615.78.08"
    property int requested: 256
    property bool busy: false
    property string error: ""
    function setValue(next) { requested = next; value = next; known = true; desired = next; }
}
"""

DISPLAY_VIBRANCE = """pragma Singleton
import QtQuick
// Screen-shader saturation double: both outputs are live in Hyprland.
QtObject {
    property int minimum: -100
    property int maximum: 100
    property int defaultValue: 16
    property bool active: true
    property var values: ({ "eDP-1": 16, "HDMI-A-1": 24 })
    property bool busy: false
    property string error: ""
    property var calls: []
    function valueFor(name) { return values[name] ?? defaultValue; }
    function hasOutput(name) { return values[name] !== undefined; }
    function setValue(name, next) {
        calls = calls.concat([[name, Math.round(next)]]);
        const copy = Object.assign({}, values); copy[name] = Math.round(next); values = copy;
    }
}
"""

# Display tools under ~/.local/bin. The transaction keeps its preview in a
# file with a real deadline, so the countdown, Keep and Revert are exercised.
DISPLAY_TOOL = r"""#!/usr/bin/env python3
import json, os, sys, time
from pathlib import Path
home = Path(os.environ["HOME"])
state = home / "fixtures/display-preview.json"
live = home / "fixtures/display-live.json"
tool = Path(sys.argv[0]).name
args = sys.argv[1:]
def arg(flag):
    return args[args.index(flag) + 1] if flag in args else None
def out(value):
    print(json.dumps(value))
    sys.exit(0)
def modes(*sizes):
    return [f"{w}x{h}@{r:.2f}Hz" for (w, h, r) in sizes]
monitors = json.loads(live.read_text()) if live.exists() else [
    {"name": "eDP-1", "description": "BOE 0x0CFD", "width": 1920, "height": 1080, "refresh_hz": 144.003,
     "x": 1920, "y": 0, "scale": 1, "transform": 0, "disabled": False, "vrr": False, "focused": True,
     "current_format": "XRGB8888", "gpu_vendor": "AMD", "drm_connector": "card2-eDP-1",
     "available_modes": modes((1920, 1080, 144.0), (1920, 1080, 60.0), (1680, 1050, 144.0), (1280, 720, 60.0)),
     "vrr_capable": None, "hdr_capable": None, "wide_color_capable": None},
    {"name": "HDMI-A-1", "description": "Samsung C27F390", "width": 1920, "height": 1080, "refresh_hz": 60.0,
     "x": 0, "y": 0, "scale": 1, "transform": 0, "disabled": False, "vrr": False, "focused": False,
     "current_format": "XRGB8888", "gpu_vendor": "NVIDIA", "drm_connector": "card1-HDMI-A-1",
     "available_modes": modes((1920, 1080, 75.0), (1920, 1080, 60.0), (1600, 900, 60.0), (1280, 1024, 60.0)),
     "vrr_capable": True, "hdr_capable": False, "wide_color_capable": False}]
if tool == "cortetsu-display-probe":
    out({"hyprland": monitors, "summary": {"connected": len(monitors), "focused": "eDP-1"}})
if tool == "cortetsu-display-plan":
    candidate = json.loads(arg("--candidate"))
    if (home / "fixtures/display-plan-blocked").exists():
        out({"ok": False, "errors": ["Las pantallas se solapan"], "warnings": []})
    out({"ok": True, "commands": candidate["outputs"], "hypr_lines": []})
if tool == "cortetsu-display-transaction":
    now = time.time()
    current = json.loads(state.read_text()) if state.exists() else {}
    if args[:1] == ["preview"]:
        state.write_text(json.dumps({"active": True, "deadline": now + int(arg("--timeout")),
                                     "candidate": json.loads(arg("--candidate"))}))
        out({"ok": True, "preview": True})
    if args[:1] == ["status"]:
        active = current.get("active") and current["deadline"] > now
        out({"active": bool(active), "remaining_seconds": round(max(0, current.get("deadline", 0) - now), 1)})
    if args[:1] == ["confirm"]:
        state.unlink(missing_ok=True)
        out({"ok": True, "confirmed": True})
    if args[:1] == ["revert"]:
        state.unlink(missing_ok=True)
        out({"ok": True, "reverted": True})
if tool == "cortetsu-display-persist":
    out({"ok": True, "persisted": True})
if tool == "cortetsu-display-presets":
    out({"ok": True, "presets": [{"name": "Escritorio", "candidate": {"outputs": []}}]} if args[:1] == ["list"] else {"ok": True})
out({"ok": False, "error": "unknown"})
"""
DISPLAY_TOOLS = ("cortetsu-display-probe", "cortetsu-display-plan", "cortetsu-display-transaction",
                 "cortetsu-display-persist", "cortetsu-display-presets")

STUBS = {
    "modules/CortetsuIdleInhibitor.qml": IDLE,
    "services/IdleInhibitor.qml": IDLE,
    "services/ConnectivityWifi.qml": WIFI,
    "services/ConnectivityBluetooth.qml": BLUETOOTH,
    "services/Connectivity.qml": CONNECTIVITY,
    "modules/CortetsuAudio.qml": AUDIO,
    "services/CortetsuPower.qml": POWER,
    "services/Brightness.qml": BRIGHTNESS,
    "services/Hypr.qml": HYPR,
    "modules/CortetsuNotifications.qml": NOTIFICATIONS,
    "modules/CortetsuWallpapers.qml": WALLPAPERS,
    "services/Nvibrant.qml": NVIBRANT,
    "services/DisplayVibrance.qml": DISPLAY_VIBRANCE,
    "services/Requests.qml": REQUESTS,
}

BINDINGS = {"ok": True, "bindings": [
    {"id": "a", "label": "Ajustes", "chord": "SUPER + I", "group": "Cortetsu", "description": "Abrir Ajustes"},
    {"id": "b", "label": "Hardware", "chord": "SUPER + H", "group": "Cortetsu", "description": "Abrir Hardware"},
    {"id": "c", "label": "Terminal", "chord": "SUPER + RETURN", "group": "Application", "description": "kitty"},
]}

# Each double command does what its mode file says, so a test can make the
# next call fail without restarting the shell.
COMMANDS = {
    # Notifications go to the call log, never to the desktop running the test.
    "pacman": '#!/bin/sh\ncat "$SETTINGS_FIXTURES/pacman-installed" 2>/dev/null\nexit 0\n',
    "pkexec": '#!/bin/sh\nprintf "pkexec %s\\n" "$*" >> "$SETTINGS_FIXTURES/calls.log"\nfor last; do :; done\nprintf "%s\\n" "$last" >> "$SETTINGS_FIXTURES/pacman-installed"\n',
    "notify-send": '#!/bin/sh\nprintf "notify-send %s\\n" "$*" >> "$SETTINGS_FIXTURES/calls.log"\n',
    "systemctl": '#!/bin/sh\nprintf "systemctl %s\\n" "$*" >> "$SETTINGS_FIXTURES/calls.log"\n'
                 'mode="$(cat "$SETTINGS_FIXTURES/systemctl-mode")"\n'
                 '[ "$mode" = ok ] || { sleep 0.25; echo "hyprsunset.service no existe" >&2; exit 5; }\n',
    "cortetsu-hook": """#!/bin/sh
echo '{"folder": "/home/prueba/hooks", "hooks": [{"event": "theme", "name": "10-luces", "state": "refused", "reason": "otros usuarios pueden escribir en 10-luces"}]}'
""",
    "cortetsu-privacy": """#!/bin/sh
[ "$1" = permissions ] && { echo '{"known": true, "grants": [{"table": "devices", "what": "camera", "app": "org.ejemplo.App", "state": "allowed"}]}'; exit 0; }
echo '{"installed": true, "watcher": "cortetsu", "paused": false, "until": 0, "known": true, "count": 62, "pinned": 1, "images": 18, "limit": 100, "deleteAfter": 0, "excluded": ["KeePassXC", "Bitwarden"], "expiring": {}}'
""",
    "hyprctl": '#!/bin/sh\nprintf "hyprctl %s\\n" "$*" >> "$SETTINGS_FIXTURES/calls.log"\n'
               '[ "$1" = reload ] && echo ok\n'
               # hyprsunset refuses the first two orders: it is not listening yet.
               '[ "$2" = temperature ] && [ -e "$SETTINGS_FIXTURES/hyprsunset-mute" ] && { echo "mudo" >&2; exit 3; }\n'
               'if [ "$2" = temperature ]; then echo x >> "$SETTINGS_FIXTURES/temperature-orders"\n'
               '[ "$(wc -l < "$SETTINGS_FIXTURES/temperature-orders")" -gt 2 ] || { echo "Couldn\'t connect" >&2; exit 3; }; fi\nexit 0\n',
    "cortetsu-keybinds": '#!/bin/sh\nprintf "cortetsu-keybinds %s\\n" "$*" >> "$SETTINGS_FIXTURES/calls.log"\n'
                         '[ "$(cat "$SETTINGS_FIXTURES/keybinds-mode")" = ok ] || exit 3\n'
                         'cat "$SETTINGS_FIXTURES/bindings.json"\n',
    # Called after the valid preferences have loaded. A nonempty directory
    # rejects both direct writes and atomic replacement, including under root.
    "cortetsu-test-block-preferences": '#!/bin/sh\nset -eu\n'
        'target="$XDG_CONFIG_HOME/cortetsu/preferences.json"\n'
        'saved="$SETTINGS_FIXTURES/preferences-before-failed-write.json"\n'
        'mv "$target" "$saved"\nmkdir "$target"\nmv "$saved" "$target/original.json"\n',
}

FAILURE_MARKERS = ("SETTINGS_FAIL", "TypeError", "ReferenceError", "is not a type", "Unable to assign",
                   "Binding loop", "Cannot anchor", "is not defined", "Cannot read property", "Failed to load",
                   "Cannot set activeFocusOnTab", "Cannot call method", "is not a function")


def terminate_and_collect(process: subprocess.Popen) -> tuple[str, str]:
    if process.poll() is None:
        try:
            process.terminate()
        except ProcessLookupError:
            pass
    try:
        return process.communicate(timeout=5)
    except subprocess.TimeoutExpired:
        try:
            process.kill()
        except ProcessLookupError:
            pass
        return process.communicate()


def build_tree(folder: Path) -> None:
    """The same overlay the runtime builder makes, plus the service doubles."""
    for name in ("modules", "components", "utils", "services", "theme"):
        shutil.copytree(ROOT / name, folder / name, dirs_exist_ok=True)
    shutil.copytree(ROOT / "assets", folder / "assets", dirs_exist_ok=True)
    for relative, text in STUBS.items():
        (folder / relative).write_text(text, encoding="utf-8")
    (folder / "BUILD.json").write_text(json.dumps({
        "schema": 1, "buildId": "20261003-000000-1", "builtAt": "2026-10-03T12:00:00+00:00",
        "repositoryRevision": "0123456789abcdef0123456789abcdef01234567"}), encoding="utf-8")


HOST_SHELL = """import QtQuick
import QtQuick.Window
import Quickshell
import "modules"
import "modules/settings"
import "services"

// The real SettingsHost: a FloatingWindow per screen, which only a Wayland
// compositor can map. Opened, browsed, closed and reopened.
ShellRoot {
    id: root
    property int step: 0
    // SettingsContext also uses ShellState. Share its actual screen state so
    // creating Content cannot replace a separately registered test object.
    readonly property var hostState: ShellState.forScreen(Quickshell.screens[0])
    SettingsHost { id: host }
    Connections {
        target: host.windows.length > 0 ? host.windows[0] : null
        function onClosed() {
            console.log("SETTINGS_HOST_CLOSED", JSON.stringify({step: root.step,
                requested: root.hostState.settings, intended: target.requestedOpen,
                visible: target.visible, nativeClosePending: target.nativeClosePending}));
        }
    }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) {
            const found = find(child, name);
            if (found) return found;
        }
        return null;
    }
    function checkWindows(open) {
        const windows = host.windows;
        if (windows.length !== Quickshell.screens.length) {
            console.log("SETTINGS_FAIL", "the host must own one window per screen");
            Qt.quit(); return false;
        }
        for (const window of windows) {
            const loader = find(window.contentItem, "settingsContentLoader");
            if (window.visible !== open || !loader || loader.active !== open || !!loader.item !== open) {
                console.log("SETTINGS_FAIL", "window visibility and loaded content", JSON.stringify({
                    step: root.step, expected: open, requested: root.hostState.settings, intended: window.requestedOpen,
                    windowState: window.screenState?.settings, sameState: window.screenState === root.hostState,
                    nativeClosePending: window.nativeClosePending, visible: window.visible,
                    loaderActive: loader?.active, content: !!loader?.item,
                    screen: window.modelData?.name, nativeScreen: window.screen?.name,
                    registered: CortetsuShellState.states.map(entry => ({screen: entry.screen?.name,
                        sameScreen: entry.screen === window.modelData, sameState: entry.state === root.hostState}))}));
                Qt.quit(); return false;
            }
        }
        return true;
    }
    Timer {
        interval: 500; repeat: true; running: true
        onTriggered: {
            root.step++;
            if (!root.hostState) {
                console.log("SETTINGS_FAIL", "the host must have its registered screen state");
                Qt.quit(); return;
            }
            const ids = SettingsController.categories.map(item => item.id);
            if (root.step === 1 || root.step === ids.length + 4)
                root.hostState.settings = true;
            else if (root.step <= ids.length + 1) {
                if (!root.checkWindows(true)) return;
                SettingsController.select(ids[root.step - 2]);
            } else if (root.step === ids.length + 2)
                root.hostState.settings = false;
            else if (root.step === ids.length + 3) {
                if (!root.checkWindows(false)) return;
            } else if (root.step === ids.length + 5) {
                if (!root.checkWindows(true)) return;
            } else if (root.step === ids.length + 6) {
                // Close the real QWindow, as the WM does, without changing
                // the fixture's requested state first.
                host.windows[0].contentItem.Window.window.close();
            } else if (root.step === ids.length + 7) {
                if (root.hostState.settings || !root.checkWindows(false)) {
                    console.log("SETTINGS_FAIL", "a native close must clear the requested state and unload content");
                    Qt.quit(); return;
                }
                root.hostState.settings = true;
            } else if (root.step === ids.length + 8) {
                if (!root.checkWindows(true)) return;
                host.windows[0].contentItem.Window.window.close();
                if (root.hostState.settings) {
                    console.log("SETTINGS_FAIL", "native close must be observed before immediate reopen");
                    Qt.quit(); return;
                }
                // Both changes reach the same deferred transition. The native
                // requested visibility must still be reset before reopening.
                root.hostState.settings = true;
            } else if (root.step === ids.length + 9) {
                if (!root.checkWindows(true)) return;
                root.hostState.settings = false;
            } else if (root.step === ids.length + 10) {
                if (!root.checkWindows(false)) return;
                console.log("SETTINGS_HOST_PASS", Quickshell.screens.length);
                Qt.quit();
            }
        }
    }
}
"""


def run_host(folder: Path) -> str:
    """Runs the real window host inside a headless weston. Returns "" without weston."""
    if not shutil.which("weston"):
        return ""
    (folder / "host.qml").write_text(HOST_SHELL, encoding="utf-8")
    runtime = folder / "wayland-runtime"
    runtime.mkdir(mode=0o700)
    compositor = subprocess.Popen(
        ["weston", "--backend=headless", "--renderer=gl", "--width=1920", "--height=1080", "--socket=cortetsu-settings"],
        env={**os.environ, "XDG_RUNTIME_DIR": str(runtime)}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(100):
            if (runtime / "cortetsu-settings").exists():
                break
            time.sleep(0.05)
        output, _ = run(folder, "host.qml", "host", timeout=60,
                        env={"LANG": "C.UTF-8", "XDG_RUNTIME_DIR": str(runtime), "WAYLAND_DISPLAY": "cortetsu-settings",
                             "QT_QPA_PLATFORM": "wayland"})
    finally:
        compositor.terminate()
        compositor.wait(timeout=10)
    return output


def run(folder: Path, shell: str, scenario: str, *, preferences: dict | str | None = None,
        scheme: dict | None = None, env: dict | None = None, timeout: int = 120, label: str = "",
        local_files: dict[str, str] | None = None) -> tuple[str, Path]:
    """Runs one scenario in its own home and returns the log and that home."""
    home = folder / f"home-{label or scenario}"
    fixtures = home / "fixtures"
    binaries = home / "bin"
    for path in (fixtures, binaries, home / ".config/cortetsu", home / "state/cortetsu"):
        path.mkdir(parents=True)
    for name, text in COMMANDS.items():
        (binaries / name).write_text(text, encoding="utf-8")
        (binaries / name).chmod(0o755)
    # Two icon themes of its own: the Icons page must not depend on which
    # themes the machine running the test has installed.
    for theme_id, theme_name in (("FixtureOne", "Fixture One"), ("FixtureTwo", "Fixture Two")):
        theme = home / "data/icons" / theme_id
        theme.mkdir(parents=True)
        (theme / "index.theme").write_text(
            f"[Icon Theme]\nName={theme_name}\nComment=Settings test fixture\n"
            "Directories=scalable/places,scalable/mimetypes,scalable/apps\n", encoding="utf-8")
        for directory, icon in (("places", "folder"), ("mimetypes", "text-x-generic"), ("apps", "utilities-terminal")):
            (theme / "scalable" / directory).mkdir(parents=True)
            (theme / "scalable" / directory / f"{icon}.svg").write_text("<svg xmlns=\"http://www.w3.org/2000/svg\"/>", encoding="utf-8")
    local = home / ".local/bin"
    local.mkdir(parents=True)
    for name in DISPLAY_TOOLS:
        (local / name).write_text(DISPLAY_TOOL, encoding="utf-8")
        (local / name).chmod(0o755)
    # Executables of the scenario under ~/.local/bin (a fake helper, for instance).
    for name, text in (local_files or {}).items():
        (local / name).write_text(text, encoding="utf-8")
        (local / name).chmod(0o755)
    native_root = os.environ.get("CORTETSU_SETTINGS_NATIVE_ROOT")
    if native_root:
        (binaries / "cortetsu-scheme").write_text(
            "#!/usr/bin/env bash\nexec env CORTETSU_REPO_ROOT=" + shlex.quote(str(REPO))
            + " CORTETSU_RESOURCE_ROOT=" + shlex.quote(str(ROOT)) + " "
            + shlex.quote(str(Path(native_root) / "cortetsu-desktop-runtime"))
            + " cortetsu-scheme \"$@\"\n", encoding="utf-8")
        (binaries / "cortetsu-scheme").chmod(0o755)
    else:
        (binaries / "cortetsu-scheme").symlink_to(ROOT / "bin/cortetsu-scheme")
    (fixtures / "systemctl-mode").write_text("ok")
    (fixtures / "keybinds-mode").write_text("ok")
    (fixtures / "bindings.json").write_text(json.dumps(BINDINGS), encoding="utf-8")
    (home / "state/cortetsu/scheme.json").write_text(
        json.dumps(scheme or {"name": "dynamic", "flavour": "default", "colours": {}}), encoding="utf-8")
    if preferences is not None:
        # A string is written as it is: a damaged file, for instance.
        text = preferences if isinstance(preferences, str) else json.dumps(preferences)
        (home / ".config/cortetsu/preferences.json").write_text(text, encoding="utf-8")
    runtime = home / "runtime"
    if scenario == "themeProjectionFailure":
        # A real per-destination I/O failure; partial palettes now resolve safely
        # through theme defaults and no longer represent a projection failure.
        (home / "state/cortetsu/kitty-colors.conf").mkdir()
    runtime.mkdir(mode=0o700)
    run_env = {**os.environ, "QT_QPA_PLATFORM": os.environ.get("CORTETSU_TEST_QPA", "offscreen"), "HOME": str(home),
               "XDG_RUNTIME_DIR": str(runtime),
               "XDG_STATE_HOME": str(home / "state"), "XDG_CONFIG_HOME": str(home / ".config"),
               "XDG_DATA_HOME": str(home / "data"),
               "GSETTINGS_BACKEND": "keyfile",
               "XDG_CACHE_HOME": str(home / ".cache"), "PATH": f'{binaries}:{os.environ["PATH"]}',
               "CORTETSU_SKIP_RELOAD": "1", "SETTINGS_FIXTURES": str(fixtures), "SETTINGS_SCENARIO": scenario,
               "CORTETSU_RENDER_DIR": os.environ.get("CORTETSU_RENDER_DIR", ""), **(env or {})}
    args = ["quickshell", "-p", str(folder / shell)]
    if scenario == "themeSlowCommit":
        lock = (home / "state/cortetsu/scheme.lock").open("w")
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            process = subprocess.Popen(args, env=run_env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            ready = fixtures / "slow-notice-ready"
            deadline = time.monotonic() + timeout
            while not ready.exists() and process.poll() is None and time.monotonic() < deadline:
                time.sleep(0.01)
            if not ready.exists():
                stdout, stderr = terminate_and_collect(process)
                raise AssertionError(
                    "the Settings runtime did not reach the slow-commit notice while the native lock was held\n"
                    + stdout + stderr
                )
            fcntl.flock(lock, fcntl.LOCK_UN)
            try:
                stdout, stderr = process.communicate(timeout=timeout)
            except subprocess.TimeoutExpired as error:
                stdout, stderr = terminate_and_collect(process)
                raise AssertionError("the slow-commit Settings runtime exceeded its timeout\n" + stdout + stderr) from error
        finally:
            if not lock.closed:
                fcntl.flock(lock, fcntl.LOCK_UN)
                lock.close()
        result = subprocess.CompletedProcess(args, process.returncode, stdout, stderr)
    else:
        result = subprocess.run(args, env=run_env, capture_output=True, text=True, timeout=timeout)
    output = result.stdout + result.stderr
    assert result.returncode == 0, output
    for marker in FAILURE_MARKERS:
        assert marker not in output, output
    return output, home


# The quality API of services/Orbital.qml (Calidad) for the Orbital doubles of
# the library tests, without its file. Paste inside their Singleton.
ORBITAL_QUALITY_API = """    // Same quality API as services/Orbital.qml, without the file.
    readonly property var qualityPresets: ({
        low: { fps: 15, particles: false, parallax: false }, medium: { fps: 25, particles: true, parallax: false },
        high: { fps: 30, particles: true, parallax: true }, ultra: { fps: 60, particles: true, parallax: true } })
    property var qualities: ({})
    function qualityFor(monitor: string): var {
        return Object.assign({ fps: 30, gpu: "integrated", particles: true, parallax: true,
            pauseOnBattery: true, pauseFullscreen: true, restoreOnStart: true }, qualities[monitor] || {});
    }
    function qualityPreset(values: var): string {
        return Object.keys(qualityPresets).find(key => Object.keys(qualityPresets[key])
            .every(field => qualityPresets[key][field] === values[field])) ?? "";
    }
    function withQuality(selection: var, values: var): var {
        return Object.assign({}, selection, { fps: values.fps, gpu: values.gpu, particles: values.particles,
            parallax: values.parallax, pauseOnBattery: values.pauseOnBattery,
            pauseFullscreen: values.pauseFullscreen, restoreOnStart: values.restoreOnStart });
    }
    function setQuality(monitor: string, values: var): void {
        const next = Object.assign({}, qualities); next[monitor] = values; qualities = next;
    }
"""
