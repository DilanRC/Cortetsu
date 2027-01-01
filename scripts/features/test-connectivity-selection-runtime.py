#!/usr/bin/env python3
"""The network and the Bluetooth device selected in Ajustes, over doubles (7.2 F06).

Lists that change order with every reading: the selection, and the password
being typed, stay with who was chosen. One that goes away leaves it to the one
in its place and nothing is asked of that one. An answer about a card or a
provider that is gone selects nobody.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
WIFI = '''pragma Singleton
import QtQuick
import Quickshell
Singleton {
    property var networks: []
    property var profiles: []
    property var details: ({})
    property var accessPoints: []
    property string detailsState: "ready"
    property string metadataError: ""
    property string staleText: ""
    property var operation: ({ id: 0, kind: "", state: "idle", target: {}, lastError: "", lastErrorCode: "" })
    property string operationState: ""
    property var operationNetwork: null
    readonly property var activeNetwork: networks.find(network => network.connected) ?? null
    property var active: null
    property var activeEthernet: null
    property var wifiDevice: null
    property var devices: []
    property var wifiDevices: []
    property bool wifiEnabled: true
    property bool hardwareEnabled: true
    property bool busy: false
    property bool connecting: false
    property bool scanning: false
    property bool refreshing: false
    property string refreshState: ""
    property string connectivity: "full"
    property var reading: ({ quality: "live", value: null, reason: "" })
    property var asked: []
    signal backendEvent()
    function strengthPercent(raw) { return Math.round(raw * 100); }
    function setScanOwner(owner, on) {}
    function refresh() {}
    function refreshDetails(device) {}
    function refreshProfiles() {}
    function connectNetwork(network, password, profile) { asked = asked.concat([`${network.name}:${password}`]); }
    function disconnectNetwork(network) { asked = asked.concat([`-${network.name}`]); }
    function forgetProfile(uuid) {}
    function setEnabled(on) {}
}
'''
SHELL = '''import QtQuick
import Quickshell
import Quickshell.Networking
import "modules/settings"
import "modules/settings/bluetooth" as Blue
import "services"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    function verify(value, reason) { if (!value) console.log("SELECT_FAIL", step, reason); else checks++; }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, name); if (hit) return hit; }
        return null;
    }
    component Net: QtObject {
        property string name
        property real signalStrength
        property bool connected: false
        property bool known: false
        property int security: WifiSecurityType.Wpa2Psk
        property var device: ({ name: "wlan0" })
    }
    Net { id: casa; name: "Casa"; signalStrength: 0.9 }
    Net { id: bar; name: "Bar"; signalStrength: 0.8 }
    Net { id: tren; name: "Tren"; signalStrength: 0.7 }
    component Dev: QtObject {
        property string name
        property string dbusPath
        property bool connected: false
        property bool paired: true
        property bool bonded: false
        property bool pairing: false
        property bool trusted: false
        property bool blocked: false
        property bool wakeAllowed: false
        property bool batteryAvailable: false
        property real battery: 0
        property string address: dbusPath
        property string icon: ""
    }
    Dev { id: a; name: "A"; dbusPath: "/a" }
    Dev { id: b; name: "B"; dbusPath: "/b" }
    Dev { id: c; name: "C"; dbusPath: "/c" }
    // Another thing with the address of B.
    Dev { id: b2; name: "B otra"; dbusPath: "/b"; paired: false }
    QtObject {
        id: blue
        property var adapter: ({ name: "x", dbusPath: "/x", discoverable: false, pairable: false, discovering: false })
        property var adapters: [adapter]
        property bool enabled: true
        property bool busy: false
        property bool discovering: false
        property string state: "enabled"
        property string authenticationNotice: ""
        property var devices: [a, b, c]
        property var operation: ({ id: 0, kind: "", state: "idle", target: null, lastError: "", lastErrorCode: "", retryable: false })
        property var asked: []
        function setScanOwner(owner, on) {}
        function connectDevice(device) { asked = asked.concat([device.name]); }
        function pairDevice(device) { asked = asked.concat([device.name]); }
    }
    FloatingWindow {
        implicitWidth: 900; implicitHeight: 900
        NetworkPage { id: net; width: 900; context: null }
        Blue.BluetoothPage { id: bt; width: 900; context: ({ bluetooth: blue }) }
    }
    readonly property var w: ConnectivityWifi
    readonly property var steps: [
        () => { w.networks = [casa, bar, tren]; return true; },
        () => net.selectedNetwork === casa,
        () => { find(net, "networkList").forceActiveFocus(); net.choose(1); verify(net.selectedNetwork === bar, "chosen"); net.password = "ejemplo-1"; tren.signalStrength = 0.95; return true; },
        () => net.filteredNetworks[0] === tren,
        () => {
            verify(net.selectedNetwork === bar && net.selectedIndex === 2 && net.password === "ejemplo-1", `the order changed and so did the selection: ${net.selectedNetwork?.name} "${net.password}"`);
            w.networks = [casa, bar, tren].reverse();
            return true;
        },
        () => find(net, "networkList").currentIndex === net.selectedIndex,
        () => {
            verify(net.selectedNetwork === bar && net.password === "ejemplo-1", "another list and the same one");
            net.connectSelected();
            verify(w.asked.join() === "Bar:ejemplo-1", w.asked.join());
            net.password = "ejemplo-2";
            // Gone: to whoever takes its place, without its password and asking nothing.
            w.networks = [casa, tren];
            return true;
        },
        () => net.selectedNetwork !== null,
        () => {
            verify(net.selectedNetwork === casa && net.password === "" && w.asked.length === 1, `left to ${net.selectedNetwork.name}`);
            // The provider goes away and comes back.
            w.networks = [];
            verify(net.selectedNetwork === null, "nobody");
            w.networks = [tren, casa];
            verify(net.selectedNetwork === casa, "the same one again");
            net.resetSelection(); tren.connected = true; w.networks = [casa, tren];
            verify(net.selectedNetwork === tren, "until somebody chooses, the one in use");
            w.staleText = "Última lectura a las 10:00 · NetworkManager no está disponible";
            verify(find(net, "networkListSummary").text === w.staleText, "since when and why");
            w.staleText = "";
            return true;
        },
        () => bt.selectedDevice === a,
        () => {
            const list = find(bt, "bluetoothDeviceList");
            list.forceActiveFocus();
            list.step(1);
            verify(bt.selectedDevice === b, "down");
            c.connected = true;
            return true;
        },
        () => bt.shownDevices[0] === c,
        () => find(bt, "bluetoothDeviceList").currentIndex === 2,
        () => {
            verify(bt.selectedDevice === b, `the order changed: ${bt.selectedDevice.name}`);
            blue.devices = [c, a];
            verify(bt.selectedDevice === a && blue.asked.length === 0, `its place is for the next: ${bt.selectedDevice.name}`);
            // Its address comes back as another thing: nobody goes back to it.
            blue.devices = [c, a, b2];
            verify(bt.selectedDevice === a, "residual selection");
            // Both providers away at once, and back the other way round.
            blue.devices = []; w.networks = [];
            w.networks = [casa, tren]; blue.devices = [a, b2, c];
            verify(bt.selectedDevice === a && net.selectedNetwork === tren, "each one its own");
            console.log("SELECT_PASS", checks);
            Qt.quit();
            return true;
        }
    ]
    Timer {
        interval: 40; repeat: true; running: true
        onTriggered: {
            try { if (root.step < root.steps.length && root.steps[root.step]()) root.step++; }
            catch (error) { console.log("SELECT_FAIL", root.step, error); Qt.quit(); }
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.log("SELECT_FAIL timeout at", root.step, net.selectedNetwork?.name, bt.selectedDevice?.name); Qt.quit(); } }
}
'''

with tempfile.TemporaryDirectory(prefix="ct-select-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "services/ConnectivityWifi.qml").write_text(WIFI)
    (folder / "shell.qml").write_text(SHELL)
    (folder / "run").mkdir(mode=0o700)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"), "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "home/.local/state"),
           "XDG_CACHE_HOME": str(folder / "home/.cache"), "XDG_RUNTIME_DIR": str(folder / "run"), "DBUS_SYSTEM_BUS_ADDRESS": "unix:path=/nonexistent", "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent"}
    for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
        env.pop(key, None)
    done = subprocess.run(["quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, text=True, capture_output=True, timeout=40)
    output = done.stdout + done.stderr
    assert "SELECT_PASS" in output and "SELECT_FAIL" not in output, output[-4000:]
    assert "Binding loop" not in output, output[-4000:]

print("PASS: the selection follows who was chosen through new orders, retired devices and providers that come back, and asks nothing of who inherits it")
