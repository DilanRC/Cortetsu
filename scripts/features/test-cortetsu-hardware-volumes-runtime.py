#!/usr/bin/env python3
"""The removable volumes panel of the Hardware Center works from the keyboard.

The real VolumesPanel, the real `cortetsu-hardware-probe` (its --volumes and
--volume commands) and Quickshell run on the offscreen platform. lsblk,
udisksctl and udevadm are doubles on PATH, and HOME, state and runtime are a
temporary tree: no real device is listed, mounted, unmounted or powered off.
Keys are real key events (QtTest TestEvent).

Needs the native hardware runtime: dist/native (scripts/build-native.sh) or a
cargo build of cortetsu/hardware-runtime-rs. Set CORTETSU_RENDER_DIR to keep
PNGs of the panel.
"""
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
RENDER_DIR = os.environ.get("CORTETSU_RENDER_DIR", "")
FIXTURE = ROOT / "hardware-runtime-rs/tests/fixtures/lsblk-volumes.json"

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
import QtTest
import Quickshell
import "modules/hardware"
import "modules"
import "theme"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property bool busy: false
    property int waitedMs: 0
    property int lists: 0
    property int mark: 0
    property real since: 0
    readonly property string state: Quickshell.env("VOLUMES_STATE")
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    function verify(value, reason) { if (!value) console.log("VOLUMES_FAIL", reason); else checks++; }
    function find(item, test) {
        if (!item) return null;
        if (test(item)) return item;
        for (const child of item.children) { const hit = find(child, test); if (hit) return hit; }
        return null;
    }
    function named(name) { return find(panel, item => item.objectName === name); }
    function textOf(name) { return named(name)?.text ?? ""; }
    function touch(name) { Quickshell.execDetached(["touch", `${state}/${name}`]); }
    function remove(name) { Quickshell.execDetached(["rm", "-f", `${state}/${name}`]); }
    function snap(name) { if (renderDir) panel.grabToImage(result => result.saveToFile(`${renderDir}/${name}.png`)); }

    Window {
        id: window
        width: 640; height: 560; visible: true; color: "#0B0D10"
        VolumesPanel { id: panel; width: 600; availableHeight: 520 }
    }
    TestEvent { id: events }
    Connections { target: panel; function onVolumesChanged() { root.lists++; } }

    readonly property var steps: [
        () => CortetsuConfig.loaded && panel.loadState === "ready",
        () => {
            const list = named("volumesList");
            verify(list !== null && list.count === 6, `six removable volumes are listed (${list?.count})`);
            verify(panel.selectedDevice === "/dev/sdb1", "the first volume is chosen");
            verify(!named("volumesState").visible, "no empty message while there are volumes");
            snap("volumes-list");
            list.forceActiveFocus();
            events.keyClick(Qt.Key_Down, Qt.NoModifier, -1);
            return true;
        },
        () => panel.selectedDevice === "/dev/sdc1",
        () => {
            verify(panel.selected.mounted === false, "the second volume is not mounted");
            verify(named("volumeMount").label === "Montar", "an unmounted volume offers Montar");
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => textOf("volumesStatus").indexOf("montado en /run/media/user/FOTOS") >= 0,
        () => {
            verify(textOf("volumesStatus").indexOf("Backup") === 0, `the status names the volume (${textOf("volumesStatus")})`);
            events.keyClick(Qt.Key_Up, Qt.NoModifier, -1);
            return true;
        },
        () => panel.selectedDevice === "/dev/sdb1" && !panel.working,
        () => {
            verify(named("volumeMount").label === "Desmontar", "a mounted volume offers Desmontar");
            events.keyClick(Qt.Key_E, Qt.NoModifier, -1);
            return true;
        },
        () => {
            verify(textOf("volumesStatus").indexOf("Pulsa Expulsar otra vez") >= 0, `ejecting a mounted volume asks first (${textOf("volumesStatus")})`);
            verify(named("volumeEject").label === "Confirmar", "the button asks for confirmation");
            snap("volumes-confirm");
            // A different row cancels the question.
            events.keyClick(Qt.Key_Down, Qt.NoModifier, -1);
            return true;
        },
        () => panel.ejectArmedDevice === "",
        () => {
            events.keyClick(Qt.Key_Up, Qt.NoModifier, -1);
            return true;
        },
        () => {
            events.keyClick(Qt.Key_E, Qt.NoModifier, -1);
            events.keyClick(Qt.Key_E, Qt.NoModifier, -1);
            return true;
        },
        () => textOf("volumesStatus").indexOf("expulsado") >= 0,
        () => {
            // udisks refuses: the Spanish reason shows, nothing else happens.
            root.touch("fail-unmount-busy");
            return true;
        },
        () => {
            events.keyClick(Qt.Key_Return, Qt.NoModifier, -1);
            return true;
        },
        () => textOf("volumesStatus").indexOf("está en uso") >= 0,
        () => {
            verify(textOf("volumesStatus").indexOf("FOTOS") === 0, "the busy message names the volume");
            snap("volumes-busy");
            root.remove("fail-unmount-busy");
            return true;
        },
        () => {
            // A udev change (two events for disk and partition) refreshes once.
            root.mark = root.lists;
            root.touch("udev-trigger");
            return true;
        },
        () => root.lists > root.mark,
        () => {
            root.mark = root.lists;
            root.since = Date.now();
            return true;
        },
        () => {
            // Nothing polls while the page sits idle.
            if (Date.now() - root.since < 1800) return false;
            verify(root.lists === root.mark, `no refresh without an event (${root.lists - root.mark} extra)`);
            return true;
        },
        () => {
            // The list is now empty (the double answers it from here on).
            root.touch("empty");
            events.keyClick(Qt.Key_A, Qt.NoModifier, -1);
            return true;
        },
        () => panel.volumes.length === 0 && named("volumesState").visible,
        () => {
            verify(named("volumesState").title === "No hay unidades extraíbles", `the empty state says so (${named("volumesState").title})`);
            verify(!named("volumeMount").enabled && !named("volumeEject").enabled, "no volume, no actions");
            snap("volumes-empty");
            root.touch("broken");
            events.keyClick(Qt.Key_A, Qt.NoModifier, -1);
            return true;
        },
        () => panel.loadState === "error",
        () => {
            verify(named("volumesState").title === "No se pudo leer la lista de unidades", "a failed read is an error, not an empty list");
            snap("volumes-error");
            return true;
        }
    ]

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log("VOLUMES_RUNTIME_PASS", root.checks); Qt.quit(); return; }
            root.busy = true;
            root.waitedMs += interval;
            try {
                if (root.steps[root.step]()) { root.step += 1; root.waitedMs = 0; }
                else if (root.waitedMs > 10000) { console.log("VOLUMES_FAIL", `step ${root.step} never became ready`); Qt.quit(); }
            } catch (error) {
                console.log("VOLUMES_FAIL", `step ${root.step}: ${error}`);
                Qt.quit();
            } finally {
                root.busy = false;
            }
        }
    }
}
"""

LSBLK = """#!/bin/sh
echo run >> "$VOLUMES_STATE/lsblk.log"
[ -e "$VOLUMES_STATE/broken" ] && { echo "lsblk: failed to parse" >&2; exit 1; }
[ -e "$VOLUMES_STATE/empty" ] && { echo '{"blockdevices":[]}'; exit 0; }
cat "$VOLUMES_STATE/lsblk.json"
"""

UDISKSCTL = """#!/bin/sh
echo "$@" >> "$VOLUMES_STATE/udisks.log"
verb="$1"
if [ -e "$VOLUMES_STATE/fail-$verb-busy" ]; then
    echo "Error $verb: GDBus.Error:org.freedesktop.UDisks2.Error.DeviceBusy: target is busy" >&2
    exit 1
fi
[ "$verb" = mount ] && echo "Mounted $3 at /run/media/user/FOTOS."
exit 0
"""

# One pair of lines per trigger file; stays idle otherwise. It records its pid so the
# test can prove the panel does not leave the monitor behind.
UDEVADM = """#!/bin/sh
echo $$ > "$VOLUMES_STATE/udevadm.pid"
while :; do
    if [ -e "$VOLUMES_STATE/udev-trigger" ]; then
        rm -f "$VOLUMES_STATE/udev-trigger"
        echo "UDEV  [1.0] change   /devices/virtual/block/sdb (block)"
        echo "UDEV  [1.0] change   /devices/virtual/block/sdb/sdb1 (block)"
    fi
    sleep 0.05
done
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-volumes-") as temporary:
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
    for name, body in (("lsblk", LSBLK), ("udisksctl", UDISKSCTL), ("udevadm", UDEVADM)):
        (doubles / name).write_text(body)
        (doubles / name).chmod(0o755)
    state = folder / "state"
    state.mkdir()
    shutil.copy(FIXTURE, state / "lsblk.json")
    (home / ".local/state/cortetsu").mkdir(parents=True)
    (home / ".config/cortetsu").mkdir(parents=True)
    (home / ".cache/cortetsu").mkdir(parents=True)
    run = home / "run"
    run.mkdir()
    run.chmod(0o700)
    env = {**os.environ, "LANG": "es_MX.UTF-8", "LC_ALL": "", "QT_QPA_PLATFORM": "offscreen",
           "HOME": str(home), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
           "XDG_RUNTIME_DIR": str(run), "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent",
           "PATH": f"{doubles}:{os.environ['PATH']}", "VOLUMES_STATE": str(state),
           "CORTETSU_RENDER_DIR": RENDER_DIR}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=120)
    output = result.stdout + result.stderr
    assert "VOLUMES_RUNTIME_PASS" in output, output
    for marker in ("VOLUMES_FAIL", "TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
        assert marker not in output, output

    calls = (state / "udisks.log").read_text().splitlines()
    expected = [
        "mount -b /dev/sdc1 --no-user-interaction",
        "unmount -b /dev/sdb1 --no-user-interaction",
        "power-off -b /dev/sdb --no-user-interaction",
        "unmount -b /dev/sdb1 --no-user-interaction",
    ]
    # The mount, the confirmed eject (unmount then power-off) and the refused unmount.
    assert calls == expected, calls
    assert "/dev/sdf" not in " ".join(calls) and "nvme" not in " ".join(calls), calls

    # open (1) + the eject rereads lsblk before powering off (+1) + 3 actions (mount, eject, refused unmount) x (revalidate + refresh) + the udev refresh + two presses of A.
    reads = len((state / "lsblk.log").read_text().splitlines())
    assert reads == 1 + 3 * 2 + 1 + 1 + 2, f"lsblk was read {reads} times"

    pid_file = state / "udevadm.pid"
    if pid_file.exists():
        pid = int(pid_file.read_text())
        for _ in range(30):
            # Dead but not collected (a container whose PID 1 reaps nobody) is dead.
            try:
                if Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[0] == "Z":
                    break
            except (FileNotFoundError, ProcessLookupError):
                break
            time.sleep(0.1)
        else:
            os.kill(pid, signal.SIGKILL)
            raise AssertionError("the udev monitor outlived the panel")

print("PASS: the volumes panel lists, mounts, asks before ejecting, reports udisks errors and follows udev events")
