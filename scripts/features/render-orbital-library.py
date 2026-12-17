#!/usr/bin/env python3
"""Render Orbital's library (Instalados) and Descubrir in Ink, Washi and
Kurogane, with the real catalog of this machine and fixed Workshop items.

Orbital is a double: no supervisor and no network. Writes
orbital-<view>-<theme>.png to --out.

    render-orbital-library.py --out DIR
"""
import argparse
import json
import os
import subprocess
import tempfile
from pathlib import Path

from settings_harness import build_tree, run

FEATURES = Path(__file__).resolve().parent
ORBITAL = (FEATURES / "bench-orbital-library.py").read_text().split('ORBITAL = """', 1)[1].split('"""', 1)[0]
ORBITAL = ORBITAL.replace("import Quickshell\n", "import QtQuick\nimport Quickshell\n", 1).replace("Singleton {\n", """Singleton {
    id: double
    Component.onCompleted: {
        const c = JSON.parse(catalogFile.text()); c.key = "[]"; double.libraryCatalog = c;
        double.preferences = Object.assign({}, double.preferences, { favorites: [c.entries[1]?.location ?? ""] });
        double.inspections = ({ [c.entries[0]?.location ?? ""]: { supported: true, capabilities: {} } });
    }
    FileView { id: catalogFile; path: Quickshell.env("ORBITAL_RENDER_CATALOG"); blockLoading: true }
""", 1)

SHELL = r"""import QtQuick
import Quickshell
import "modules"
import "modules/wallpaper"
import "components"
import "services"
import "theme"

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    readonly property string theme: Quickshell.env("THEME_ID")
    readonly property bool ready: CortetsuConfig.loaded && CortetsuThemes.reconciled
        && CortetsuDesign.materialStyle === ({ ink: 0, washi: 1, kurogane: 2 })[theme]
    property int step: 0
    property int failures: 0
    function check(ok, reason) { if (!ok) { failures++; console.log("LIBRARY_FAIL", reason); } }
    // Behaviour of the shared header and sidebar, on the real catalog.
    function checkLibrary() {
        const entries = library.allEntries;
        const counts = library.kindCounts;
        check(entries.length > 0, "the catalog has entries");
        check(counts.all === entries.length && counts.scene + counts.video + counts.web + counts.image === entries.length,
            `kind counts add up (${JSON.stringify(counts)} of ${entries.length})`);
        check(!library.hasFilters && !find(library, "resetFilters").visible, "no filter: no reset button");
        check(find(library, "libraryDensity").visible, "density button sits in the header of Instalados");
        check(find(library, "monitorPicker").visible === (Quickshell.screens.length > 1), "the monitor picker needs more than one screen");
        check(!find(library, "outputState").visible, "a Steam project's playback panel states the output, not a second line");
        check(find(library, "librarySummary").text.includes("·") && find(library, "librarySummary").text.includes("Steam Workshop"), `unfiltered summary lists totals (${find(library, "librarySummary").text})`);
        library.kind = "video";
        check(library.hasFilters && find(library, "resetFilters").visible, "a type filter shows the reset button");
        check(library.kindCounts.video === counts.video && library.kindCounts.all === counts.all, "type counts ignore the active filter");
        check(library.filtered.length === counts.video && !find(library, "librarySummary").text.includes("·") && find(library, "librarySummary").text.endsWith("fondos"), `filtered summary says N de M fondos (${find(library, "librarySummary").text})`);
        library.query = "zzzz-no-match";
        check(library.filtered.length === 0 && find(library, "emptyResetFilters").visible, "an empty result offers the reset beside the message");
        library.favoritesOnly = true; library.recentOnly = true; library.compatibleOnly = true; library.collection = "x"; library.folder = "/nowhere";
        library.resetFilters();
        check(!library.hasFilters && library.query === "" && library.kind === "all" && library.folder === "" && library.collection === ""
            && !library.favoritesOnly && !library.recentOnly && !library.compatibleOnly, "resetFilters restores every filter");
        check(library.filtered.length === entries.length, "after the reset the whole library is listed");
        library.selectedPath = library.entries[0]?.location ?? "";
    }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const f = find(child, name); if (f) return f; }
        return null;
    }
    Window {
        id: window
        width: 1600; height: 900; visible: true
        color: CortetsuDesign.colorSumi
        CortetsuInkPanel {
            anchors.fill: parent
            anchors.margins: 16
            SteamLibrary {
                id: library
                anchors.fill: parent
                anchors.margins: 20
                initialMonitor: "eDP-1"
                Component.onCompleted: selectedPath = Orbital.libraryCatalog?.entries[0]?.location ?? ""
            }
        }
    }
    Timer {
        interval: 1800; repeat: true; running: root.ready
        onTriggered: {
            root.step++;
            if (root.step === 1) {
                root.checkLibrary();
                window.contentItem.grabToImage(r => { r.saveToFile(`${root.out}/orbital-library-${root.theme}.png`); library.discover = true; });
            } else if (root.step === 2) {
                const browser = root.find(library, "workshopGrid").parent;
                const entries = Orbital.libraryCatalog.entries;
                const thumbs = {};
                browser.items = entries.slice(0, 12).map((e, i) => {
                    thumbs[String(i)] = e.preview;
                    return { id: String(i), title: e.title, type: ["video", "scene", "web"][i % 3],
                        compatibility: ["supported", "probable", "unsupported"][i % 3],
                        reason: ["Vídeo: lo reproduce linux-wallpaperengine con libmpv", "Escena: se comprueba el proyecto instalado antes de aplicarlo", "Web: bloqueado, el motor ejecuta Chromium sin sandbox"][i % 3],
                        fileSize: 48000000, subscriptions: 2942, favorited: 318, timeUpdated: 1796239821, tags: ["Video", "Relaxing", "Anime", "3840 x 2160"], installed: i === 1,
                        description: "Muestra fija para el render." };
                });
                browser.thumbs = thumbs;
                browser.pages = 1000; browser.total = 2720553; browser.page = 1;
                browser.loading = false; browser.errorCode = ""; browser.errorText = "";
                browser.selectedId = "0";
            } else if (root.step === 3) {
                window.contentItem.grabToImage(r => {
                    r.saveToFile(`${root.out}/orbital-discover-${root.theme}.png`);
                    root.check(!root.find(library, "libraryDensity").visible, "Descubrir has no card density button");
                    if (root.failures === 0) console.log("SETTINGS_RUNTIME_PASS 1");
                    Qt.quit();
                });
            }
        }
    }
}
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    catalog = json.loads(subprocess.run([os.path.expanduser("~/.local/bin/cortetsu-orbital"), "catalog"],
                                        capture_output=True, check=True).stdout)
    for entry in catalog["entries"]:
        entry["libraryRoots"] = []
        entry["almamuCandidate"] = entry.get("type") in ("scene", "video")
    with tempfile.TemporaryDirectory(prefix="cortetsu-orbital-render-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        (folder / "services/Orbital.qml").write_text(ORBITAL, encoding="utf-8")
        # The Settings double has no static catalog; the library needs one.
        walls = folder / "modules/CortetsuWallpapers.qml"
        walls.write_text(walls.read_text().replace(
            "QtObject {\n", "QtObject {\n    property var list: []\n    property bool applying: false\n    function reload(): void {}\n", 1))
        (folder / "orbital.qml").write_text(SHELL, encoding="utf-8")
        (folder / "catalog.json").write_text(json.dumps(catalog), encoding="utf-8")
        for theme in ("ink", "washi", "kurogane"):
            output, _ = run(folder, "orbital.qml", "orbital", label=theme,
                            preferences={"schema": 1, "themeId": theme},
                            scheme={"schema": 2, "themeId": theme, "name": theme, "flavour": "default",
                                    "variant": "tonal-spot", "origin": "theme", "colours": {}},
                            env={"CORTETSU_RENDER_DIR": str(args.out.resolve()), "THEME_ID": theme,
                                 "ORBITAL_RENDER_CATALOG": str(folder / "catalog.json")})
            assert "SETTINGS_RUNTIME_PASS" in output, output[-3000:]
            print("RENDERED", theme, flush=True)


if __name__ == "__main__":
    main()
