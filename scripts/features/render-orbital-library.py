#!/usr/bin/env python3
"""Render SUPER+W's library as a copy of Wallpaper Engine: Instalados, with a
selection, the filters and the sort list, Descubrir, Workshop and the
properties, with the real catalog of this machine and fixed Workshop items.
Ink is rendered in full; Washi and Kurogane only the first four views and the
empty states, to show that the palette does not follow the theme.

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

from settings_harness import ORBITAL_QUALITY_API, ROOT, build_tree, run

FEATURES = Path(__file__).resolve().parent
ORBITAL = (FEATURES / "bench-orbital-library.py").read_text().split('ORBITAL = """', 1)[1].split('"""', 1)[0]
ORBITAL = ORBITAL.replace("@ORBITAL_QUALITY_API@", ORBITAL_QUALITY_API)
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
import "theme/ThemeProfiles.js" as ThemeProfiles

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    readonly property string theme: Quickshell.env("THEME_ID")
    // Creating the singleton is what hands the theme its tokens.
    readonly property var colours: CortetsuColours
    readonly property bool ready: CortetsuConfig.loaded && CortetsuThemes.reconciled
        && CortetsuDesign.materialStyle === (ThemeProfiles.tokens(theme).materialStyle ?? 0)
    property int step: 0
    property int failures: 0
    function check(ok, reason) { if (!ok) { failures++; console.log("LIBRARY_FAIL", reason); } }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const f = find(child, name); if (f) return f; }
        return null;
    }
    function shot(name) { window.contentItem.grabToImage(r => r.saveToFile(`${root.out}/${name}-${root.theme}.png`)); }
    // Behaviour of the filters, on the real catalog.
    function checkLibrary() {
        const entries = library.allEntries;
        const counts = library.kindCounts;
        check(entries.length > 0, "the catalog has entries");
        check(counts.all === entries.length && counts.scene + counts.video + counts.web + counts.image === entries.length,
            `kind counts add up (${JSON.stringify(counts)} of ${entries.length})`);
        check(!library.hasFilters, "no filter at the start");
        library.kinds = ["video"];
        check(library.hasFilters && library.filtered.length === counts.video, `one type ticked lists only it (${library.filtered.length}/${counts.video})`);
        library.kinds = library.toggleIn(library.kinds, library.allKinds, "video");
        check(library.kinds.length === library.allKinds.length, "unticking the last type ticks them all");
        library.query = "zzzz-no-match";
        check(library.filtered.length === 0 && find(library, "emptyResetFilters").visible, "an empty result offers the reset beside the message");
        library.favoritesOnly = true; library.recentOnly = true; library.compatibleOnly = true; library.collection = "x"; library.folder = "/nowhere";
        library.kinds = ["web"]; library.origins = ["static"];
        library.resetFilters();
        check(!library.hasFilters && library.query === "" && library.kinds.length === 4 && library.origins.length === 3 && library.folder === ""
            && library.collection === "" && !library.favoritesOnly && !library.recentOnly && !library.compatibleOnly, "resetFilters restores every filter");
        check(library.filtered.length === entries.length, "after the reset the whole library is listed");
        library.sortDescending = true;
        check(library.filtered[0].title >= library.filtered[library.filtered.length - 1].title, "the arrow reverses the order");
        library.sortDescending = false;
        check(find(library, "weTile") !== null, "the grid draws tiles");
    }
    Window {
        id: window
        width: 1920; height: 1080; visible: true
        color: "black"
        SteamLibrary {
            id: library
            anchors.fill: parent
            initialMonitor: "eDP-1"
        }
    }
    Timer {
        interval: 1200; repeat: true; running: root.ready
        onTriggered: {
            root.step++;
            const entries = Orbital.libraryCatalog.entries;
            if (root.step === 1) {
                root.checkLibrary();
                root.check(library.perPage === 15 && library.pageEntries.length === Math.min(15, library.filtered.length),
                    `Instalados lists 15 per page by default (${library.pageEntries.length})`);
                root.check(!root.find(library, "weOpenFolder") && !root.find(library, "weOpenFile"), "the foot has no open buttons");
                library.selectedPath = "";
            } else if (root.step === 3) {
                root.shot("orbital-01-instalados");
            } else if (root.step === 4) {
                library.selectedPath = entries[3]?.location ?? entries[0].location;
            } else if (root.step === 5) {
                root.shot("orbital-02-seleccion");
            } else if (root.step === 6) {
                library.filtersOpen = true;
            } else if (root.step === 7) {
                root.shot("orbital-03-filtros");
            } else if (root.step === 8) {
                library.openMenu = "sort";
            } else if (root.step === 9) {
                root.shot("orbital-04-orden");
            } else if (root.step === 10) {
                library.openMenu = "";
                library.filtersOpen = false;
                // The rest does not change with the theme, except the empty states.
                if (root.theme !== "ink") { root.step = 26; return; }
                library.tab = "discover";
            } else if (root.step === 12) {
                library.workshop.selectedId = library.workshop.known[Object.keys(library.workshop.known)[2]]?.id ?? "";
            } else if (root.step === 13) {
                root.shot("orbital-05-descubrir");
            } else if (root.step === 14) {
                library.tab = "workshop";
            } else if (root.step === 16) {
                root.shot("orbital-06-workshop");
                root.check(find(library, "workshopGrid") !== null, "the Workshop grid exists");
            } else if (root.step === 17) {
                library.tab = "installed";
                library.selectedPath = entries.find(e => e.type === "scene")?.location ?? entries[0].location;
            } else if (root.step === 19) {
                root.shot("orbital-07-propiedades");
            } else if (root.step === 20) {
                library.dialog = "quality";
            } else if (root.step === 21) {
                root.shot("orbital-08-calidad");
            } else if (root.step === 22) {
                const dialog = find(library, "weQualityDialog");
                root.check(dialog?.visible && dialog.preset === "high", `Calidad opens on the «Alta» preset (${dialog?.preset})`);
                find(library, "weQuality-low").clicked();
                root.check(dialog.draft.fps === 15 && !dialog.draft.particles && dialog.preset === "low", "a preset fills the rows");
                find(library, "weQualityCancel").clicked();
                root.check(library.dialog === "" && Orbital.qualityFor(library.monitor).fps === 30, "Cancelar drops the draft");
                library.dialog = "screens";
            } else if (root.step === 23) {
                root.shot("orbital-09-pantallas");
                root.check(find(library, "weScreen-" + Quickshell.screens[0]?.name) !== null, "Elegir pantalla draws the monitor");
            } else if (root.step === 24) {
                library.dialog = "";
                library.tab = "workshop";
                library.workshop.filtersOpen = true;
            } else if (root.step === 26) {
                root.shot("orbital-10-workshop-filtros");
            } else if (root.step === 27) {
                library.tab = "wallhaven";
                CortetsuConfig.enabledIntegrations = CortetsuConfig.enabledIntegrations.filter(id => id !== "INT-PERS-01");
            } else if (root.step === 28) {
                root.shot("orbital-11-wallhaven-apagado");
                root.check(find(library, "wallhavenOff").visible && !find(library, "wallhavenSearch"), "off, the Wallhaven tab is only its switch");
            } else if (root.step === 29) {
                find(library, "wallhavenOff").activated();
            } else if (root.step === 31) {
                root.check(!find(library, "wallhavenOff").visible && find(library, "wallhavenGrid").count > 0, "its button turns it on and searches");
                root.shot("orbital-12-wallhaven");
                find(library, "wallhavenDownload").clicked();
            } else if (root.step === 33) {
                root.check(find(library, "wallhavenApply").visible, "once downloaded it can be put as wallpaper right there");
                root.shot("orbital-13-wallhaven-descargado");
                find(library, "wallhavenDisable").clicked();
            } else if (root.step === 34) {
                root.check(!find(library, "wallhavenSearch") && find(library, "wallhavenOff").visible, "turning it off destroys the browser");
                library.tab = "installed";
                library.selectedPath = "";
                Orbital.libraryCatalog = Object.assign({}, Orbital.libraryCatalog, { entries: [] });
            } else if (root.step === 35) {
                root.shot("orbital-14-vacia");
                root.check(find(library, "libraryEmpty").visible, "an empty library says so");
            } else if (root.step === 36) {
                find(library, "libraryEmpty").activated();
                root.check(library.tab === "wallhaven", "and leads to where wallpapers are");
                if (root.failures === 0) console.log("SETTINGS_RUNTIME_PASS 1");
                Qt.quit();
            }
        }
    }
}
"""

FAKE = r"""#!/bin/sh
# A fixed Workshop: the page of the requested order, then its thumbnails.
case "$1 $2" in
  "workshop browse")
    sort=trend
    while [ $# -gt 0 ]; do [ "$1" = "--sort" ] && sort="$2"; shift; done
    file="@FIXTURES@/workshop-$sort.json"
    [ -f "$file" ] || file="@FIXTURES@/workshop-trend.json"
    cat "$file" ;;
  "wallhaven browse") cat "@FIXTURES@/wallhaven.json" ;;
  "wallhaven download") printf '{"event":"downloaded","id":"%s","path":"@FIXTURES@/%s.png"}\n' "$3" "$3" ;;
  "workshop status") echo '{"event":"status","items":{}}' ;;
  catalog) echo '{"entries":[],"assets":[],"errors":[]}' ;;
esac
"""


def workshop_fixtures(folder: Path, catalog: dict) -> str:
    """Six pages of 30 fixed Workshop items made from the catalog's own previews."""
    entries = [e for e in catalog["entries"] if e.get("preview")] or catalog["entries"]
    fixtures = folder / "workshop"
    fixtures.mkdir()
    kinds = ["video", "scene", "scene", "video", "scene", "web"]
    for shift, sort in enumerate(("trend", "toprated", "mostrecent", "totaluniquesubscribers")):
        items = []
        for index in range(30):
            entry = entries[(index * 3 + shift * 7) % len(entries)]
            kind = kinds[(index + shift) % len(kinds)]
            items.append({"id": str(shift * 100 + index), "title": entry.get("title") or f"Fondo {index}", "type": kind,
                          "compatibility": "unsupported" if kind == "web" else "supported",
                          "reason": "Web: bloqueado, el motor ejecuta Chromium sin sandbox" if kind == "web"
                          else "Vídeo: lo reproduce linux-wallpaperengine con libmpv",
                          "fileSize": 19_000_000 + index * 1_000_000, "subscriptions": 2942 + index * 17, "favorited": 318,
                          "timeUpdated": 1796239821, "tags": ["Landscape" if index % 2 else "Anime", "Relaxing", "2560 x 1440"],
                          "installed": index == 4, "thumbnail": entry.get("preview") or "",
                          "description": "Muestra fija para el render."})
        page = {"event": "page", "schemaVersion": 1, "page": 1, "pages": 1000, "total": 2720553, "stale": False,
                "warning": None, "items": items}
        (fixtures / f"workshop-{sort}.json").write_text(json.dumps(page) + "\n", encoding="utf-8")
    page = {"event": "page", "pages": 40, "stale": False, "items": [
        {"id": f"wh{index:04}", "thumbnail": entries[index * 2 % len(entries)].get("preview") or "", "resolution": "3840x2160",
         "fileSize": 4_200_000 + index * 90_000, "pageUrl": "https://wallhaven.cc/"} for index in range(24)]}
    (fixtures / "wallhaven.json").write_text(json.dumps(page) + "\n", encoding="utf-8")
    return FAKE.replace("@FIXTURES@", str(fixtures))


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
            "QtObject {\n", "QtObject {\n    property var list: []\n    property bool applying: false\n    property string wallsdir: \"/home/prueba/Fondos\"\n    property bool scanning: false\n    function reload(): void {}\n", 1))
        (folder / "orbital.qml").write_text(SHELL, encoding="utf-8")
        (folder / "catalog.json").write_text(json.dumps(catalog), encoding="utf-8")
        helper = workshop_fixtures(folder, catalog)
        for theme in json.loads((ROOT / "theme/ThemePalettes.json").read_text()):
            output, _ = run(folder, "orbital.qml", "orbital", label=theme,
                            preferences={"schema": 1, "themeId": theme},
                            scheme={"schema": 2, "themeId": theme, "name": theme, "flavour": "default",
                                    "variant": "tonal-spot", "origin": "theme", "colours": {}},
                            local_files={"cortetsu-orbital": helper},
                            timeout=300,
                            env={"CORTETSU_RENDER_DIR": str(args.out.resolve()), "THEME_ID": theme,
                                 "ORBITAL_RENDER_CATALOG": str(folder / "catalog.json")})
            assert "SETTINGS_RUNTIME_PASS" in output, output[-3000:]
            print("RENDERED", theme, flush=True)


if __name__ == "__main__":
    main()
