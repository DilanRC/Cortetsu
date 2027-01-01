"""Exercise adapter queues and profile confirmation with an isolated nmcli fixture."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[2]
with tempfile.TemporaryDirectory(prefix="cortetsu-connectivity-test-") as temporary:
    root = Path(temporary)
    for name in ("ConnectivityWifi.qml", "ConnectivityNmAdapter.qml", "ConnectivityPolicy.js", "Reading.js"):
        shutil.copy(repo / "cortetsu/services" / name, root / name)
    state = root / "fixture.json"
    state.write_text(json.dumps({"profiles": ["12345678-abcd-1234-abcd-123456789012", "12345678-abcd-1234-abcd-123456789013"], "autoconnect": True, "ipv4": {"method": "auto", "addresses": "", "gateway": "", "dns": "", "ignore-auto-dns": "no"}}))
    binary = root / "nmcli"
    binary.write_text('''#!/usr/bin/env python3
import json, os, sys, time
from pathlib import Path
args = sys.argv[1:]
assert "example-only-passphrase" not in " ".join(args)
state = Path(os.environ["CONNECTIVITY_FIXTURE"])
data = json.loads(state.read_text())
if args == ["monitor"]:
    # The service stops and comes back, as nmcli tells it, when the test says.
    # To every adapter listening: each one has its own monitor.
    told = state.with_name("told")
    while not told.exists(): time.sleep(.05)
    print(told.read_text(), end="", flush=True)
    while True: time.sleep(60)
if "wifi" in args and "radio" in args: print("enabled")
elif "delete" in args:
    data["profiles"].remove(args[-1]); state.write_text(json.dumps(data))
elif "add" in args:
    data["profiles"].append(args[args.index("connection.uuid") + 1]); state.write_text(json.dumps(data))
elif "modify" in args:
    if "ipv4.method" in args:
        for key in data["ipv4"]: data["ipv4"][key] = args[args.index("ipv4." + key) + 1]
    else: data["autoconnect"] = args[-1] == "yes"
    state.write_text(json.dumps(data))
elif "up" in args:
    assert "passwd-file" not in args
    assert data.get("passwordReceived") and data.get("flags") == 0
    assert data.get("savedUuid") == args[args.index("uuid") + 1]
    data["activatedAfterSave"] = True; state.write_text(json.dumps(data))
elif "device" in args and "wifi" in args:
    print("*:AA\\\\:BB\\\\:CC\\\\:DD\\\\:EE\\\\:FF: Same SSID :82:5180 MHz:WPA2:wlan0")
    print(":AA\\\\:BB\\\\:CC\\\\:DD\\\\:EE\\\\:00: Same SSID :42:2412 MHz:WPA2:wlan0")
elif "GENERAL.DBUS-PATH" in args: print("/device/" + args[-1])
elif "device" in args and args[-1].startswith("usb"):
    # Slow, and about whoever had the name when it was asked.
    life = state.with_name("life").read_text()
    with state.with_name("asked").open("a") as asked: asked.write(args[-1] + "\\n")
    time.sleep(.6)
    print("GENERAL.DEVICE:usb0\\nGENERAL.HWADDR:" + life + "\\nIP4.ADDRESS[1]:192.0.2.7/24")
elif "device" in args:
    print("GENERAL.DEVICE:wlan0\\nGENERAL.CON-UUID:12345678-abcd-1234-abcd-123456789012\\nGENERAL.CONNECTION:Different profile name\\nIP4.ADDRESS[1]:192.0.2.1/24\\nIP4.DNS[1]:192.0.2.53")
elif "uuid" in args:
    print("802-11-wireless.ssid: Same SSID \\nconnection.interface-name:wlan0")
    for key, value in data["ipv4"].items(): print("ipv4." + key + ":" + value)
else:
    for uuid in data["profiles"]: print(uuid + ":Different profile name:802-11-wireless:" + ("yes" if data["autoconnect"] else "no") + ":")
''')
    binary.chmod(0o700)
    # Shadows the native helper on PATH so the real NetworkManager is never reached.
    helper = root / "cortetsu-connectivity-secret"
    helper.write_text('''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
assert len(sys.argv) == 2 and "example-only-passphrase" not in " ".join(sys.argv)
assert sys.stdin.read() == "example-only-passphrase"
state = Path(os.environ["CONNECTIVITY_FIXTURE"])
data = json.loads(state.read_text())
assert sys.argv[1] in data["profiles"]
data.update(passwordReceived=True, flags=0, savedUuid=sys.argv[1])
state.write_text(json.dumps(data))
print("CREDENTIAL_SAVED")
''')
    helper.chmod(0o700)
    # The probe answers as it does with a real scan: wlan0 after a while, wlan1
    # never. How it tells them apart is tested in hardware-runtime-rs.
    probe = root / ".local/bin/cortetsu-hardware-probe"
    probe.parent.mkdir(parents=True)
    probe.write_text('''#!/bin/sh
[ "$1" = --wifi-scan ] || exit 2
case "$2" in
  wlan0) sleep 1.2; echo '{"outcome":"fresh"}' ;;
  *) sleep 0.5; echo '{"outcome":"timeout"}' ;;
esac
''')
    probe.chmod(0o700)
    (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import Quickshell.Io
import "."
ShellRoot {
    id: root
    property int step: 0
    property bool scanned: false
    property double scanStarted: 0
    ConnectivityNmAdapter {
        id: hidden
        onScanFinished: (device, outcome) => {
            const took = Date.now() - root.scanStarted;
            if (device === "wlan0") {
                if (!root.check(outcome === "fresh" && took >= 1000, "scan reported before LastScan moved: " + outcome + " " + took)) return;
                if (!root.check(hidden.scan("wlan1"), "second scan refused")) return;
            } else {
                if (!root.check(outcome === "timeout", "a scan that never came was called " + outcome)) return;
                console.log("PASS_SCAN", "LastScan decides, not the accepted request");
                root.scanned = true;
            }
        }
        Component.onCompleted: { root.scanStarted = Date.now(); hidden.scan("wlan0"); }
        onMutationFinished: (operationId, success, code, message, retryable) => {
            if (operationId === 77) {
                if (!root.check(success, "hidden activation fixture failed: " + message)) return;
                console.log("PASS_HIDDEN", "PSK persisted+verified by helper before activation, only through stdin");
                console.log("PASS_ADAPTER", "UUID operations and IPv4 confirmed, gone targets, multiple BSSID, whitespace");
                root.step = 5;
            }
        }
    }
    // The card asked about is replaced while its answer is on its way.
    ConnectivityNmAdapter {
        id: relieved
        property var told: []
        onScanFinished: (device, outcome) => {
            told = told.concat([device + ":" + outcome]);
            if (root.check(told.join() === "wlan1:timeout", "the late answer of another card: " + told)) console.log("PASS_RELIEVED");
        }
        Component.onCompleted: { scan("wlan0"); root.check(scan("wlan1") && !scan("wlan2x".slice(0, 0)), "the new card waits for the old one"); }
    }
    // A card that is replaced by another with its name, and a NetworkManager
    // that stops, while the answer about the first is on its way.
    ConnectivityNmAdapter {
        id: reborn
        property int part: 0
        function put(name, text) { file.path = Quickshell.env("HOME") + "/" + name; file.setText(text); }
        readonly property FileView file: FileView { blockWrites: true; atomicWrites: true; printErrors: false }
        readonly property FileView asked: FileView { path: Quickshell.env("HOME") + "/asked"; blockAllReads: true; printErrors: false }
        // At once: the next answers may be in before anybody looks.
        onRadioReadyChanged: if (!radioReady && part === 5) {
            part = 6;
            Qt.callLater(() => root.check(!details.usb0, "the service before still speaks"));
        }
        readonly property Timer look: Timer {
            interval: 30; running: true; repeat: true
            onTriggered: {
                const now = reborn.details.usb0?.macAddress ?? "";
                if (reborn.part === 0 && reborn.radioReady && !reborn.busy) { reborn.put("life", "ONE"); reborn.refreshDetails("usb0"); reborn.part = 1; }
                else if (reborn.part === 1 && reborn.job?.kind === "details" && reborn.asked.text() !== undefined) { reborn.part = 2; wait = 6; }
                else if (reborn.part === 2 && --wait <= 0) { reborn.expire("usb0"); reborn.put("life", "TWO"); reborn.refreshDetails("usb0"); reborn.part = 3; }
                else if (reborn.part === 3 && now) {
                    if (!root.check(now === "TWO", "the answer about the card before: " + now)) return;
                    reborn.keepDevices(["wlan0"]);
                    if (!root.check(!reborn.details.usb0, "a card that is gone keeps its data")) return;
                    reborn.refreshDetails("usb0"); reborn.part = 4; wait = 6;
                } else if (reborn.part === 4 && reborn.job?.kind === "details" && --wait <= 0) {
                    reborn.put("told", "NetworkManager is stopped\\nNetworkManager is running\\n"); reborn.part = 5;
                } else if (reborn.part === 6 && reborn.radioReady && reborn.accessPoints.length === 2 && !reborn.busy) {
                    root.check(!reborn.details.usb0, "and nobody asks for what is gone");
                    console.log("PASS_REBORN"); reborn.part = 7;
                }
            }
            property int wait: 0
        }
    }
    readonly property var wifi: ConnectivityWifi
    Component.onCompleted: console.log("TEST_STARTED", wifi.operation.state)
    function check(condition, message) {
        if (!condition) { console.error("FAIL", message); Qt.quit(); }
        return condition;
    }
    Timer {
        interval: 250; running: true; repeat: true
        onTriggered: {
            if (root.step === 5 && root.scanned && reborn.part === 7) Qt.quit();
            if (root.step === 0) {
                if (root.wifi.profiles.length !== 2 || !root.wifi.profiles[0].ssid || root.wifi.accessPoints.length !== 2) return;
                if (!root.check(root.wifi.profiles[0].ssid === " Same SSID ", "SSID whitespace lost")) return;
                if (!root.check(!root.wifi.staleText && root.wifi.nm?.readAt > 0, "a fresh list says nothing")) return;
                root.wifi.nm.lastError = "parado";
                if (!root.check(/^Última lectura a las \\d\\d:\\d\\d · parado$/.test(root.wifi.staleText), root.wifi.staleText)) return;
                root.wifi.nm.lastError = "";
                if (!root.check(root.wifi.accessPoints[0].bssid !== root.wifi.accessPoints[1].bssid, "BSSID collapsed")) return;
                root.wifi.forgetProfile("12345678-abcd-1234-abcd-123456789012");
                if (!root.check(root.wifi.operation.state === "forgetting", "forget optimistic completion")) return;
                root.step = 1;
            } else if (root.step === 1) {
                if (root.wifi.operation.state !== "idle") return;
                if (!root.check(root.wifi.profiles.length === 1, "forget not confirmed by UUID inventory")) return;
                root.wifi.setAutoconnect("12345678-abcd-1234-abcd-123456789013", false);
                if (!root.check(root.wifi.operation.state === "changing", "autoconnect optimistic completion")) return;
                root.step = 2;
            } else if (root.step === 2) {
                if (root.wifi.operation.state !== "idle") return;
                if (!root.check(!root.wifi.profiles[0].autoconnect, "autoconnect not confirmed")) return;
                root.wifi.setIpv4("12345678-abcd-1234-abcd-123456789013", "manual", "192.0.2.2/24", "192.0.2.254", "192.0.2.53");
                if (!root.check(root.wifi.operation.state === "changing", "IPv4 optimistic completion")) return;
                root.step = 3;
            } else if (root.step === 3) {
                if (root.wifi.operation.state !== "idle") return;
                if (!root.check(root.wifi.profiles[0].ipv4.method === "manual", "IPv4 not confirmed")) return;
                root.wifi.connectNetwork(null, "", null);
                if (!root.check(root.wifi.operation.state === "failed" && root.wifi.operation.lastErrorCode === "ap-unavailable", "gone native target not handled")) return;
                hidden.createHidden(77, "12345678-abcd-1234-abcd-123456789014", "Hidden Fixture", "wlan0", "wpa-psk", "example-only-passphrase");
                root.step = 4;
            }
        }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.error("FAIL", "adapter test deadline", root.step, root.scanned, reborn.part, reborn.radioReady, reborn.accessPoints.length, reborn.busy, JSON.stringify(reborn.details)); Qt.quit(); } }
}
''')
    env = dict(os.environ, HOME=str(root), PATH=f"{root}:{os.environ['PATH']}", CONNECTIVITY_FIXTURE=str(state), QT_QPA_PLATFORM="offscreen")
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(root / "shell.qml"), "--no-color"], env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
    assert result.returncode == 0 and "PASS_ADAPTER" in result.stdout and "FAIL" not in result.stdout, result.stdout
    assert "TypeError" not in result.stdout and "ReferenceError" not in result.stdout and " WARN" not in result.stdout, result.stdout
    processes = subprocess.run(["ps", "-eo", "args"], text=True, stdout=subprocess.PIPE, check=True).stdout
    assert str(binary) not in processes, "fixture nmcli process survived shell exit"
    assert len(json.loads(state.read_text())["profiles"]) == 2
    assert json.loads(state.read_text())["passwordReceived"] is True
    assert json.loads(state.read_text())["activatedAfterSave"] is True
    assert json.loads(state.read_text())["flags"] == 0
    assert all(mark in result.stdout for mark in ("PASS_HIDDEN", "PASS_SCAN", "PASS_RELIEVED", "PASS_REBORN")), result.stdout
    assert "example-only-passphrase" not in result.stdout
print("PASS: isolated nmcli runtime verifies profile operations without touching user profiles")
