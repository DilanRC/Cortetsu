#!/usr/bin/env python3
"""The Hardware Center's E/S page fits its window at 768 and 600 px of screen height.

The real IOPage (with the real VolumesPanel, PortsPanel and probes) runs in
Quickshell on the offscreen platform at the page size Content.qml gives it on
a 768 px and a 600 px tall screen, with four disks and a network that is up.
lsblk and udevadm are doubles on PATH, /proc is a temporary tree built from
the ports fixtures, and HOME, state and runtime are temporary: no real device
or socket is read. The test measures that no panel's content reaches below
the page, and that the lists scroll inside their panels instead. A double of
Docker's daemon holds port 22: its container is named, and stopped from the panel.

Needs the native hardware runtime: dist/native (scripts/build-native.sh) or a
cargo build of cortetsu/hardware-runtime-rs. Set CORTETSU_RENDER_DIR to keep
PNGs of the page.
"""
import os
import json
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
RENDER_DIR = os.environ.get("CORTETSU_RENDER_DIR", "")
LSBLK = ROOT / "hardware-runtime-rs/tests/fixtures/lsblk-volumes.json"
EMPTY = Path(tempfile.gettempdir()) / "cortetsu-io-layout-empty-lsblk.json"
EMPTY.write_text('{"blockdevices":[]}')
PORTS = ROOT / "hardware-runtime-rs/tests/fixtures/ports"

candidates = [
    REPO / "dist/native/cortetsu-hardware-runtime",
    ROOT / "hardware-runtime-rs/target/release/cortetsu-hardware-runtime",
    ROOT / "hardware-runtime-rs/target/debug/cortetsu-hardware-runtime",
]
runtime = next((c for c in candidates if c.is_file() and os.access(c, os.X_OK)), None)
if runtime is None:
    print("SKIP: no native hardware runtime (scripts/build-native.sh)")
    sys.exit(0)

SHELL = """import QtQuick
import QtQuick.Window
import Quickshell
import "modules/hardware"
import "modules"
import "theme"

ShellRoot {
    id: root
    property int step: 0
    property int waitedMs: 0
    property bool busy: false
    property bool grabbed: false
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    readonly property int pageHeight: parseInt(Quickshell.env("PAGE_HEIGHT"))
    readonly property int pageWidth: parseInt(Quickshell.env("PAGE_WIDTH"))
    readonly property real minPanel: 220
    readonly property bool volumesEmpty: Quickshell.env("VOLUMES_EMPTY") === "1"
    readonly property string expectScroll: Quickshell.env("EXPECT_SCROLL")
    readonly property var snapshot: ({
        disk: { usage: 61, used_gb: 300, total_gb: 500, free_gb: 200 },
        disk_io: { device: "nvme0n1", model: "Test", read_mib_s: 1, write_mib_s: 2 },
        disks_io: [
            { device: "nvme0n1", model: "Samsung", read_mib_s: 1, write_mib_s: 2 },
            { device: "sda", model: "WD Blue", rotational: true, read_mib_s: 0, write_mib_s: 0 },
            { device: "sdb", model: "Crucial", read_mib_s: 0, write_mib_s: 0 },
            { device: "sdc", model: "Kingston", read_mib_s: 0, write_mib_s: 0 }
        ],
        network: { interface: "wlan0", ssid: "Casa", rx_mbps: 3, tx_mbps: 1, rx_total_gb: 12, tx_total_gb: 2,
            signal_dbm: -50, bitrate_mbps: 866, ipv4: "192.168.1.5", mac: "aa:bb:cc:dd:ee:ff" }
    })

    function find(item, test) {
        if (!item) return null;
        if (test(item)) return item;
        for (const child of item.children) { const hit = find(child, test); if (hit) return hit; }
        return null;
    }
    function named(name) { return find(page, item => item.objectName === name); }
    // Bottom edge of an item in page coordinates.
    function bottom(item) { return item.mapToItem(page, 0, item.height).y; }
    // Lowest bottom edge of anything visible inside `item`.
    function lowest(item) {
        let low = bottom(item);
        for (const child of item.children) {
            if (!child.visible || child.height <= 0) continue;
            low = Math.max(low, lowest(child));
        }
        return low;
    }

    Window {
        id: window
        width: root.pageWidth + 40; height: root.pageHeight + 40; visible: true; color: "#0B0D10"
        IOPage {
            id: page
            x: 20; y: 20
            width: root.pageWidth; height: root.pageHeight
            snapshot: root.snapshot
        }
    }

    readonly property var steps: [
        () => CortetsuConfig.loaded && named("volumesList") !== null && named("portsList") !== null
            && (root.volumesEmpty || named("volumesList").count > 0) && named("portsList").count > 0
            && (!root.volumesEmpty || named("volumesState").visible),
        // The daemon has its own deadline: on a loaded machine the first reading
        // may name no container, and the next one does.
        () => !!named("portsPanel").selected?.container,
        () => {
            const scroller = named("ioScroller");
            const panels = ["volumesPanel", "portsPanel"].map(name => named(name));
            let ok = true;
            const check = (condition, reason) => { if (!condition) { console.log("LAYOUT_FAIL", reason); ok = false; } };
            check(scroller && scroller.clip, "the page clips what it scrolls");
            for (const panel of panels) {
                check(panel !== null && panel.clip, "a list panel clips its own content");
                const top = panel.mapToItem(scroller.contentItem, 0, 0).y;
                console.log("LAYOUT", panel.objectName, "top", Math.round(top), "height", Math.round(panel.height),
                    "content", Math.round(scroller.contentHeight), "page", Math.round(page.height));
                // The panel lies inside what the page can scroll to.
                check(top + panel.height <= scroller.contentHeight + 0.5, `${panel.objectName} reaches past the scrollable content`);
                // The list and the buttons fit in the panel: the actions are never clipped away.
                const list = find(panel, item => item.objectName === "volumesList" || item.objectName === "portsList");
                const refresh = find(panel, item => item.objectName === "volumeRefresh" || item.objectName === "portRefresh");
                const listBottom = list.mapToItem(panel, 0, list.height).y;
                const buttonBottom = refresh.mapToItem(panel, 0, refresh.height).y;
                check(listBottom <= panel.height + 0.5, `${panel.objectName} list is clipped (${listBottom} > ${panel.height})`);
                check(buttonBottom <= panel.height + 0.5, `${panel.objectName} buttons are clipped (${buttonBottom} > ${panel.height})`);
                check(panel.height >= Math.min(root.minPanel, panel.naturalHeight) - 0.5, `${panel.objectName} is too short (${panel.height})`);
            }
            // A page taller than the window scrolls; one that fits does not.
            check(scroller.interactive === (scroller.contentHeight > scroller.height), "scrolling follows the overflow");
            console.log("LAYOUT scrolls", scroller.interactive);
            if (root.expectScroll === "no")
                check(!scroller.interactive, "this height needs no scrolling");
            // With no volumes the ports take the room the volumes would have had.
            if (root.volumesEmpty && root.expectScroll === "no")
                check(panels[1].height > panels[0].height + 40, `ports take the empty volumes' room (${panels[1].height} vs ${panels[0].height})`);
            // A list that takes the focus is brought into view.
            if (scroller.interactive) {
                scroller.contentY = 0;
                const last = panels[1];
                find(last, item => item.objectName === "portsList").forceActiveFocus();
                check(scroller.contentY + scroller.height >= last.mapToItem(scroller.contentItem, 0, last.height).y - 0.5,
                    "the focused list's panel is scrolled into view");
            }
            // The container of port 22, and room for every button's text.
            const ports = panels[1];
            check(ports.selected?.container?.name === "tienda-web-1", `the container is named (${JSON.stringify(ports.selected)})`);
            for (const name of ["portOpen", "portCopy", "portStop", "portRefresh"]) {
                const button = named(name);
                check(button.visible && button.implicitWidth <= button.width + 0.5, `${name} fits (${button.implicitWidth} > ${button.width})`);
            }
            if (!ok) { console.log("LAYOUT_DONE"); Qt.quit(); }
            if (renderDir) page.grabToImage(result => { result.saveToFile(`${renderDir}/io-${root.pageHeight}.png`); root.grabbed = true; });
            else root.grabbed = true;
            return true;
        },
        () => root.grabbed,
        () => {
            named("portsPanel").stop();
            if (named("portsPanel").stopping !== "") { console.log("LAYOUT_FAIL the first press already stops"); Qt.quit(); }
            named("portsPanel").stop();
            return true;
        },
        () => {
            if (named("portsNotice").text !== "tienda-web-1 está parado")
                return false;
            console.log("LAYOUT_PASS");
            Qt.quit();
            return true;
        }
    ]

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            root.busy = true;
            root.waitedMs += interval;
            try {
                if (root.steps[root.step]()) { root.step += 1; root.waitedMs = 0; }
                else if (root.waitedMs > 10000) { console.log("LAYOUT_FAIL", `step ${root.step} never became ready`); Qt.quit(); }
            } catch (error) {
                console.log("LAYOUT_FAIL", `step ${root.step}: ${error}`);
                Qt.quit();
            } finally {
                root.busy = false;
            }
        }
    }
}
"""

LSBLK_DOUBLE = """#!/bin/sh
cat "$LAYOUT_STATE/lsblk.json"
"""
UDEVADM_DOUBLE = """#!/bin/sh
sleep 600
"""

# Page size Content.qml gives IOPage: the panel is min(820, screen - 72) tall and
# min(1120, width - 96) wide; inside it 2 * comfortable margins, the header (50),
# the tabs and two standard gaps.
MARGIN, HEADER, TABS, GAP = 16, 50, 40, 12


def page_size(screen_width, screen_height):
    panel_w = min(1120, screen_width - 96)
    panel_h = min(820, screen_height - 72)
    return panel_w - 2 * MARGIN, panel_h - 2 * MARGIN - HEADER - TABS - 2 * GAP


CONTAINER = "ab" * 32
asked = []


def docker(listener):
    """The daemon: one container, tienda-web-1, on 0.0.0.0:22 and [::]:22."""
    while True:
        try:
            client, _ = listener.accept()
        except OSError:
            return
        with client:
            line = client.recv(4096).decode().split("\r\n")[0]
            asked.append(line)
            if line.startswith("GET "):
                body = json.dumps([{"Id": CONTAINER, "Names": ["/tienda-web-1"], "Image": "nginx",
                                    "Labels": {"com.docker.compose.project": "tienda"},
                                    "Ports": [{"IP": ip, "PublicPort": 22, "Type": "tcp"} for ip in ("0.0.0.0", "::")]}])
                client.sendall(f"HTTP/1.0 200 OK\r\n\r\n{body}".encode())
            else:
                client.sendall(b"HTTP/1.0 204 No Content\r\n\r\n")


failures = []
with tempfile.TemporaryDirectory(prefix="cortetsu-iolayout-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".local/bin").mkdir(parents=True)
    probe = home / ".local/bin/cortetsu-hardware-probe"
    probe.write_text(f'#!/bin/sh\nexec "{runtime}" cortetsu-hardware-probe "$@"\n')
    probe.chmod(0o755)
    doubles = folder / "doubles"
    doubles.mkdir()
    for name, body in (("lsblk", LSBLK_DOUBLE), ("udevadm", UDEVADM_DOUBLE)):
        (doubles / name).write_text(body)
        (doubles / name).chmod(0o755)
    state = folder / "state"
    state.mkdir()
    proc = folder / "proc"
    (proc / "net").mkdir(parents=True)
    uid = str(os.getuid())
    for table in ("tcp", "tcp6", "udp", "udp6"):
        text = (PORTS / table).read_text()
        (proc / "net" / table).write_text(text.replace("  1000 ", f"  {uid} "))
    (proc / "777").mkdir()
    (proc / "777/comm").write_text("dockerd\n")
    (folder / "docker.pid").write_text("777")
    listener = socket.socket(socket.AF_UNIX)
    listener.bind(str(folder / "docker.sock"))
    listener.listen()
    threading.Thread(target=docker, args=(listener,), daemon=True).start()
    (home / ".local/state/cortetsu").mkdir(parents=True)
    (home / ".config/cortetsu").mkdir(parents=True)
    (home / ".cache/cortetsu").mkdir(parents=True)
    run = home / "run"
    run.mkdir()
    run.chmod(0o700)
    # (label, screen, volumes listed, scrolling must not be needed)
    scenarios = [("1080", (1920, 1080), True, True), ("768", (1366, 768), True, False),
                 ("600", (1024, 600), True, False), ("768 sin unidades", (1366, 768), False, False),
                 ("1080 sin unidades", (1920, 1080), False, True)]
    for label, (screen_w, screen_h), with_volumes, fits in scenarios:
        shutil.copy(LSBLK if with_volumes else EMPTY, state / "lsblk.json")
        width, height = page_size(screen_w, screen_h)
        env = {**os.environ, "LANG": "es_MX.UTF-8", "LC_ALL": "", "QT_QPA_PLATFORM": "offscreen",
               "HOME": str(home), "XDG_CACHE_HOME": str(home / ".cache"),
               "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
               "XDG_RUNTIME_DIR": str(run), "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent",
               "PATH": f"{doubles}:{os.environ['PATH']}", "LAYOUT_STATE": str(state),
               "CORTETSU_DOCKER_PIDFILE": str(folder / "docker.pid"), "CORTETSU_DOCKER_SOCKET": str(folder / "docker.sock"),
               "CORTETSU_PROCFS_ROOT": str(proc), "CORTETSU_SERVICES_FILE": str(PORTS / "services"),
               "CORTETSU_RENDER_DIR": RENDER_DIR, "PAGE_HEIGHT": str(height), "PAGE_WIDTH": str(width),
               "VOLUMES_EMPTY": "" if with_volumes else "1", "EXPECT_SCROLL": "no" if fits else ""}
        env.pop("WAYLAND_DISPLAY", None)
        result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                                capture_output=True, text=True, timeout=120)
        output = result.stdout + result.stderr
        print(f"--- screen {label}: page {width}x{height}")
        print("\n".join(line for line in output.splitlines() if "LAYOUT" in line))
        for marker in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
            if marker in output:
                failures.append(f"{label}: {marker}")
        if "LAYOUT_PASS" not in output:
            failures.append(f"{label}: layout")
        stops = [line for line in asked if line.startswith("POST ")]
        asked.clear()
        if stops != [f"POST /containers/{CONTAINER}/stop HTTP/1.0"]:
            failures.append(f"{label}: stopped {stops}")

EMPTY.unlink(missing_ok=True)
assert not failures, failures
print("PASS: the E/S page fits its window at 1080, 768 and 600 px of screen height")
