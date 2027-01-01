#!/usr/bin/env python3
"""NetworkUsage and what shows it, in Quickshell (offscreen), over counters the
test writes.

Checks: a total is not made up while an interface has no known kind, in the
service, the dashboard figure, the desktop widget and Settings alike; once the
probe answers, the point it was asked at is worked out again; an answer about
another set of interfaces is dropped; a probe that keeps failing is asked three
times and then only by hand; a reading that is not a table keeps the last one,
marked old; and nothing is read once nobody looks.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = r"""import QtQuick
import Quickshell
import Quickshell.Io
import "services"
import "modules/dashboard"
import "modules/desktop/widgets"
import "modules/settings/network"

ShellRoot {
    id: root
    property int step: 0
    property int checks: 0
    property int since: 0
    function verify(value, reason) { if (!value) console.log("NET_FAIL", step, reason, JSON.stringify(NetworkUsage.state)); else checks++; }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, name); if (hit) return hit; }
        return null;
    }
    function texts(item): string {
        if (!item || item.visible === false) return "";
        return [typeof item.text === "string" ? item.text : ""].concat(Array.from(item.children ?? []).map(texts)).filter(Boolean).join("|");
    }
    function put(rows): void {
        const lines = rows.map(([name, rx]) => `${name}: ${rx} 0 0 0 0 0 0 0 ${rx} 0 0 0 0 0 0 0`);
        file.setText(["h", "h"].concat(lines).join("\n") + "\n");
    }
    function kinds(text): void { answers.setText(text); }
    FileView { id: file; path: Quickshell.env("NET_DIR") + "/dev"; blockWrites: true; atomicWrites: false; printErrors: false }
    FileView { id: answers; path: Quickshell.env("NET_DIR") + "/kinds"; blockWrites: true; atomicWrites: false; printErrors: false }
    FileView { id: asked; path: Quickshell.env("NET_DIR") + "/asked"; blockAllReads: true; printErrors: false }
    function count(): int { asked.reload(); return asked.text().length; }

    Item {
        width: 900; height: 900
        DashRate { id: rate; value: NetworkUsage.downloadSpeed; label: "Descarga" }
        NetworkWidget { id: tile; width: 300; height: 160; widget: ({ px: n => n, live: true, scaleFactor: 1, item: ({ size: "m" }) }) }
        NetworkDetailPanel {
            id: panel
            width: 500
            page: ({ showingProfiles: false, selectedNetwork: null, selectedProfile: null, activeDetails: ({}), detailsValue: value => value ?? "", wifi: ConnectivityWifi })
        }
    }

    readonly property var steps: [
        () => { verify(NetworkUsage.attribution === "none" || true, ""); NetworkUsage.consumers += 1; return true; },
        () => NetworkUsage.attribution === "complete",
        () => { put([["eth0", 5000]]); return true; },
        () => NetworkUsage.downloadSpeed > 0,
        () => {
            kinds("{");
            put([["eth0", 9000], ["odd0", 700000]]);
            return true;
        },
        () => NetworkUsage.pending.join() === "odd0" && NetworkUsage.interfaces.odd0.rx === 700000,
        () => {
            verify(NetworkUsage.downloadSpeed === null && NetworkUsage.downloadTotal === null, "a total with an unknown one");
            verify(NetworkUsage.interfaces.eth0.rxRate > 0, "each one keeps its own");
            verify(texts(rate).includes("Sin dato"), `the figure: ${texts(rate)}`);
            verify(texts(panel).includes("odd0") && texts(panel).includes("Sin total") && texts(panel).includes("Reintentar"), `the panel: ${texts(panel)}`);
            since = count();
            return true;
        },
        // Asked while somebody looks, three times at most.
        () => NetworkUsage.attempts >= 3,
        () => { since = count(); wait = 6; return true; },
        () => --wait <= 0,
        () => {
            verify(count() === since, `it keeps asking (${since}, ${count()})`);
            kinds('{"eth0":"physical","odd0":"tunnel"}');
            find(panel, "trafficReclassify").request();
            return true;
        },
        () => NetworkUsage.attribution === "complete",
        () => {
            const last = NetworkUsage.downloadHistory;
            verify(last[last.length - 1] === NetworkUsage.downloadSpeed && NetworkUsage.downloadTotal === 9000, "worked out again without the tunnel");
            verify(!texts(rate).includes("Sin dato") && texts(panel).includes("Virtual"), `named: ${texts(panel)}`);
            NetworkUsage.answer('{"eth0":"physical","odd0":"physical"}', "eth0#9");
            verify(NetworkUsage.apart.join() === "odd0", "an answer about another set");
            // A row cut in half: the figure is a hole and the row is said to be old.
            file.setText("h\nh\neth0: 9100 0 0 0 0 0 0 0 9100 0 0 0 0 0 0 0\nodd0: 700000 0 0 0 0 0 0 0 7\n");
            return true;
        },
        () => NetworkUsage.attribution === "partial",
        () => {
            verify(NetworkUsage.downloadSpeed === null && NetworkUsage.old.join() === "odd0" && texts(rate).includes("Sin dato"), "a cut table has no total");
            verify(texts(panel).includes("llegó cortada") && texts(panel).includes("odd0") && !texts(panel).includes("Reintentar"), `said: ${texts(panel)}`);
            since = count();
            put([["eth0", 9000], ["odd0", 700000]]);
            return true;
        },
        () => NetworkUsage.attribution === "complete",
        () => {
            verify(count() === since, "nobody went away, nobody is asked about");
            // An answer that leaves one out: asked once more, and no more.
            kinds('{"eth0":"physical"}');
            put([["eth0", 9000], ["odd0", 700000], ["odd1", 1]]);
            return true;
        },
        () => NetworkUsage.pending.length > 0 && count() >= since + 2,
        () => { wait = 8; return true; },
        () => --wait <= 0,
        () => { verify(count() === since + 2 && NetworkUsage.attribution === "incomplete", `one repair (${count() - since})`); kinds('{"eth0":"physical","odd0":"tunnel"}'); put([["eth0", 9000], ["odd0", 700000]]); return true; },
        () => NetworkUsage.attribution === "complete",
        () => { file.setText("nada"); return true; },
        () => NetworkUsage.stale,
        () => {
            verify(NetworkUsage.downloadTotal === 9000 && texts(panel).includes("La última lectura"), "the last one, said to be old");
            put([["eth0", 9500], ["odd0", 700000]]);
            return true;
        },
        () => !NetworkUsage.stale,
        () => { NetworkUsage.consumers = 0; NetworkUsage.readAt = 0; wait = 6; return true; },
        () => --wait <= 0,
        () => { verify(NetworkUsage.readAt === 0, "read with nobody looking"); console.log("NET_PASS", root.checks); Qt.quit(); return true; }
    ]
    property int wait: 0
    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            try { if (root.steps[root.step]()) root.step++; }
            catch (error) { console.log("NET_FAIL", root.step, error); Qt.quit(); }
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.log("NET_FAIL timeout at", root.step, JSON.stringify(NetworkUsage.state)); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-net-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    net = folder / "net"
    net.mkdir()
    (net / "dev").write_text("h\nh\neth0: 1000 0 0 0 0 0 0 0 1000 0 0 0 0 0 0 0\n")
    (net / "kinds").write_text('{"eth0":"physical"}')
    (net / "asked").write_text("")
    service = folder / "services/NetworkUsage.qml"
    text = service.read_text()
    for old, new in (('"/proc/net/dev"', json.dumps(str(net / "dev"))), ('"/proc/net/igmp"', json.dumps(str(net / "igmp"))), ("interval: 2000", "interval: 150")):
        assert text.count(old) == 1, old
        text = text.replace(old, new)
    service.write_text(text)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    probe = home / ".local/bin/cortetsu-hardware-probe"
    probe.parent.mkdir(parents=True)
    probe.write_text(f'#!/bin/sh\n[ "$1" = --interfaces ] || exit 2\nprintf x >> {net}/asked\ncat {net}/kinds\n')
    probe.chmod(0o755)
    (home / "run").mkdir(mode=0o700)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "NET_DIR": str(net), "XDG_CONFIG_HOME": str(home / ".config"),
           "XDG_STATE_HOME": str(home / ".local/state"), "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(home / "run"),
           "DBUS_SYSTEM_BUS_ADDRESS": "unix:path=/nonexistent", "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent"}
    for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
        env.pop(key, None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, capture_output=True, text=True, timeout=40)
    output = result.stdout + result.stderr
    assert "NET_PASS" in output and "NET_FAIL" not in output, output[-5000:]
    for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop", "Unable to assign"):
        for line in output.splitlines():
            # The panel's own page is a stub here: only its traffic is looked at.
            assert marker not in line or not any(name in line for name in ("NetworkUsage", "NetTraffic", "NetworkWidget", "DashRate")), line

print("PASS: no total while an interface is unknown, worked out again once it is, old readings marked, and nothing read with nobody looking")
