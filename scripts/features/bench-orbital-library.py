#!/usr/bin/env python3
"""Orbital library benchmark in an isolated, offscreen Quickshell.

Measures the library view only (no supervisor, no renderer): time to build the
view, to the first ready thumbnail, a search pass, a scroll sweep and the RSS
of the process. The catalog is the real one (`cortetsu-orbital catalog`) or
that one repeated up to --entries N, so large libraries reuse real previews.

    bench-orbital-library.py [--entries N] [--runs R] [--json]
"""
import argparse
import json
import os
import shutil
import statistics
import subprocess
import tempfile
import time
from pathlib import Path

from settings_harness import ORBITAL_QUALITY_API

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
SCRIPTS = Path(__file__).resolve().parent
sys_path = str(SCRIPTS)

ORBITAL = """pragma Singleton
import Quickshell
import Quickshell.Io

Singleton {
    property bool available: true
    property var backends: [{ id: "almamu-wayland", available: true }]
    property var inspections: ({})
    property var preferences: ({ monitors: {}, previous: {}, favorites: [], collections: {}, libraryRoots: [], playlists: {}, profiles: {}, history: [] })
    property var outputs: ({})
    property var diagnostics: ({})
    property var libraryView: ({})
    function saveLibraryView(view: var): void { libraryView = view; }
    property int libraryPreviewRevision: 0
    property string previewData: ""
    function requestPreview(location: string): bool { return false; }
    function clearPreview(): void {}
    property var libraryCatalog: null
    property string error: ""
    property string errorCode: ""
    property string colourState: ""
    property string colourError: ""
    property string colourPreview: ""
    function output(monitor: string): var { return outputs[monitor] || {}; }
    function ensure(): void {}
    function retainLibrary(): void {}
    function releaseLibrary(): void {}
    function inspect(location: string): void {}
    function apply(monitor: string, selection: var): bool { return true; }
    function send(message: var): bool { return true; }
    readonly property var runningStates: ["preparing", "applying", "active", "paused"]
    function stop(monitor: string): bool { return true; }
    function adoptColours(preview: string): bool { return true; }
@ORBITAL_QUALITY_API@
}
""".replace("@ORBITAL_QUALITY_API@", ORBITAL_QUALITY_API)

SHELL = """import QtQuick
import Quickshell
import "modules/wallpaper"
import "services"

ShellRoot {
    id: shell
    property real t0: Date.now()
    property real built: 0
    property real firstThumb: 0
    property int frames: 0
    function images(item, out) {
        if (!item) return out;
        if (item.status !== undefined && item.sourceSize !== undefined && String(item.source).startsWith("file://")) out.push(item);
        for (const child of item.children ?? []) images(child, out);
        return out;
    }
    function grid(item) {
        if (!item) return null;
        if (item.cellHeight !== undefined && item.contentY !== undefined) return item;
        for (const child of item.children ?? []) { const g = grid(child); if (g) return g; }
        return null;
    }
    FloatingWindow {
        id: window
        implicitWidth: 1600; implicitHeight: 900; visible: true
        FrameAnimation { running: true; onTriggered: shell.frames++ }
        Loader {
            anchors.fill: parent
            sourceComponent: SteamLibrary { initialMonitor: "eDP-1"; Component.onCompleted: shell.built = Date.now() }
            id: loader
        }
    }
    Timer {
        interval: 5; repeat: true; running: shell.firstThumb === 0
        onTriggered: {
            if (Date.now() - shell.t0 > 20000) { console.log("BENCH_FAIL no thumbnail"); Qt.quit(); }
            if (shell.images(loader.item, []).some(i => i.status === Image.Ready)) {
                shell.firstThumb = Date.now();
                measure.start();
            }
        }
    }
    Timer {
        id: measure
        interval: 300
        onTriggered: {
            const library = loader.item;
            const s0 = Date.now();
            library.query = "a";
            const visible = library.filtered.length;
            const search = Date.now() - s0;
            library.query = "";
            const g = shell.grid(library);
            shell.frames = 0;
            const sweepStart = Date.now();
            sweep.g = g; sweep.start = sweepStart; sweep.restart();
            shell.result = { searchMs: search, matches: visible };
        }
    }
    property var result: ({})
    Timer {
        id: sweep
        property var g
        property real start
        interval: 16; repeat: true
        onTriggered: {
            const max = Math.max(0, g.contentHeight - g.height);
            g.contentY = Math.min(max, g.contentY + g.cellHeight / 2);
            if (g.contentY >= max || Date.now() - start > 4000) {
                stop();
                const seconds = (Date.now() - start) / 1000;
                const r = Object.assign({}, shell.result, {
                    buildMs: shell.built - shell.t0,
                    firstThumbMs: shell.firstThumb - shell.t0,
                    entries: loader.item.allEntries.length,
                    scrollFps: shell.frames / seconds,
                    scrolledPx: g.contentY
                });
                console.log("BENCH_RESULT " + JSON.stringify(r));
                Qt.quit();
            }
        }
    }
}
"""


def catalog(entries: int) -> dict:
    raw = subprocess.run([os.path.expanduser("~/.local/bin/cortetsu-orbital"), "catalog"],
                         capture_output=True, check=True).stdout
    data = json.loads(raw)
    base = data["entries"]
    if entries and base:
        grown = []
        while len(grown) < entries:
            for e in base:
                copy = dict(e)
                copy["location"] = f"{e['location']}#{len(grown)}"
                copy["libraryRoots"] = []
                copy["almamuCandidate"] = e.get("type") in ("scene", "video")
                grown.append(copy)
                if len(grown) == entries:
                    break
        data["entries"] = grown
    else:
        for e in base:
            e["libraryRoots"] = []
            e["almamuCandidate"] = e.get("type") in ("scene", "video")
    return data


def run_once(folder: Path, catalog_path: Path) -> dict:
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"),
           "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache"), "ORBITAL_BENCH_CATALOG": str(catalog_path),
           "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    proc = subprocess.Popen(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    peak = 0
    while proc.poll() is None:
        try:
            for line in Path(f"/proc/{proc.pid}/status").read_text().splitlines():
                if line.startswith("VmRSS:"):
                    peak = max(peak, int(line.split()[1]))
        except OSError:
            pass
        time.sleep(0.05)
    out = proc.stdout.read()
    for line in out.splitlines():
        if "BENCH_RESULT " in line:
            result = json.loads(line.split("BENCH_RESULT ", 1)[1])
            result["peakRssMiB"] = round(peak / 1024, 1)
            return result
    raise SystemExit(out[-3000:])


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--entries", type=int, default=0)
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="cortetsu-orbital-bench-") as temporary:
        folder = Path(temporary)
        for name in ("modules", "components", "services", "theme", "assets", "utils"):
            shutil.copytree(ROOT / name, folder / name)
        (folder / "services/Orbital.qml").write_text(ORBITAL)
        extra = SCRIPTS / "bench-orbital-doubles"
        if extra.is_dir():
            for item in extra.iterdir():
                shutil.copy(item, folder / "services" / item.name)
        (folder / "shell.qml").write_text(SHELL)
        (folder / "home/.config/cortetsu").mkdir(parents=True)
        catalog_path = folder / "catalog.json"
        catalog_path.write_text(json.dumps(catalog(args.entries)))
        fake = folder / "home/.local/bin/cortetsu-orbital"
        fake.parent.mkdir(parents=True)
        fake.write_text(f"#!/bin/sh\nexec cat '{catalog_path}'\n")
        fake.chmod(0o755)
        runs = [run_once(folder, catalog_path) for _ in range(args.runs)]
    summary = {key: round(statistics.median(r[key] for r in runs), 1)
               for key in runs[0] if isinstance(runs[0][key], (int, float))}
    print(json.dumps(summary) if args.json else "\n".join(f"{k}: {v}" for k, v in summary.items()))


if __name__ == "__main__":
    main()
