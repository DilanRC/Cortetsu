#!/usr/bin/env python3
"""Launcher 2.0: optional search providers, one secondary action per result, TR-04.

The real launcher Content, its services and Ajustes › Lanzador run in Quickshell.
plocate, qalc, cortetsu-emoji and cortetsu-scheme are doubles that log every run,
so the test sees which probes start. Two runs, each in its own home:

- «on», default preferences: every prefix starts its probe (the control for the
  second run); an answer that arrives after the user changed the query is
  dropped, for files and for the calculator (TR-04: the doubles ignore SIGTERM
  and answer late on purpose); Mayús+Intro runs the result's secondary action
  and Intro keeps the primary one; a copied result enters the calculator history
  (listed by an empty «calc », Intro recovers it, Mayús+Intro copies it, and it
  persists in the state file); «caso» copies one spelling of a text; the order buttons move the palette sections
  and the quick commands, and both choices persist.
- «off», with every provider switched off: no probe starts, no prefix gives a
  result, the palette is empty and the rows that lead to a mode are gone.
"""
import json
import shutil
import tempfile
from pathlib import Path

from settings_harness import ROOT, build_tree, run

SHELL = r"""import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "modules"
import "modules/launcher"
import "modules/launcher/services"
import "modules/settings/sections" as Sections
import "theme"

ShellRoot {
    id: root
    readonly property bool allOff: Quickshell.env("PROVIDERS_RUN") === "off"
    property int step: 0
    property int checks: 0
    property int waited: 0
    property bool busy: false
    property double since: 0
    property var calcResults: []

    TestEvent { id: events }
    FileView { id: probes; path: Quickshell.env("PROBE_LOG"); blockLoading: true; printErrors: false }
    function ran(line) { probes.reload(); probes.waitForJob(); return String(probes.text()).includes(line); }
    function verify(value, reason) { if (!value) console.log("SETTINGS_FAIL", reason); else checks++; }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, name); if (hit) return hit; }
        return null;
    }
    function texts(item) {
        let out = typeof item.text === "string" ? [item.text] : [];
        for (const kid of item.children ?? []) out = out.concat(texts(kid));
        return out;
    }
    function grid() { return find(launcher, "launcherAppList"); }
    function search() { return find(launcher, "launcherSearch"); }
    function type(text) { state.launcher = true; search().text = text ? CortetsuConfig.actionPrefix + text : ""; return true; }
    function enter(modifiers) {
        search().forceActiveFocus();
        events.keyClick(Qt.Key_Return, modifiers, -1);
    }
    function pause(ms) {
        if (!since) since = Date.now();
        if (Date.now() - since < ms) { waited = 0; return false; }
        since = 0;
        return true;
    }
    function hint() { return find(launcher, "launcherSecondaryHint"); }
    function press(name) {
        const button = find(section, name);
        button.clicked();
        return true;
    }
    function paletteKinds() {
        const kinds = [];
        for (const row of Actions.palette("")) {
            const kind = row.id.split(":")[0];
            if (!kinds.includes(kind)) kinds.push(kind);
        }
        return kinds.join(",");
    }

    QtObject {
        id: state
        property bool launcher: true
        property bool session: false
        property bool dashboard: false
    }

    Window {
        id: window
        width: 1600; height: 900; visible: true
        Content {
            id: launcher
            screenState: state
            panels: null
            maxHeight: 860
            width: implicitWidth
            height: implicitHeight
        }
    }
    Window {
        width: 900; height: 1400; visible: true
        Sections.LauncherSection {
            id: section
            width: 860
            context: QtObject { function openSurface(name) {} }
        }
    }

    Connections {
        target: root.allOff || !root.watchCalc ? null : Calc
        function onResultChanged() { if (Calc.result) root.calcResults = root.calcResults.concat([Calc.result]); }
    }
    property bool watchCalc: false

    readonly property var enabledSteps: [
        () => CortetsuConfig.loaded && grid()?.count === 2,
        () => {
            verify(CortetsuConfig.launcherProvidersOff.length === 0, "every provider is on by default");
            verify(paletteKinds() === "action,settings,app", `default palette order (${paletteKinds()})`);
            window.requestActivate();
            return true;
        },
        () => window.active,
        // TR-04, files. First the query is abandoned with no new run to replace
        // it, so only the startedFor guard stands between the answer and the list.
        () => type("files slow"),
        () => ran("plocate slow"),
        () => type("files s"),
        () => ran("plocate-answered slow"),
        () => pause(500),
        () => {
            verify(Files.status === "idle" && Files.results.length === 0, `an answer for an abandoned query was shown (${Files.status})`);
            probes.setText("");
            probes.waitForJob();
            return true;
        },
        // Then it is replaced by another query while it still runs.
        () => type("files slow"),
        () => ran("plocate slow"),
        () => type("files fast"),
        () => Files.status === "ready",
        () => {
            verify(Files.results.map(hit => hit.name).join() === "fast.txt", `only the active query's hits (${JSON.stringify(Files.results)})`);
            verify(ran("plocate-answered slow"), "the abandoned run did answer");
            return true;
        },
        () => grid().count === 1 && grid().currentItem,
        () => {
            verify(hint().visible && hint().text === "Mayús+Intro · Abrir la carpeta", `files hint (${hint().text})`);
            enter(Qt.ShiftModifier);
            return true;
        },
        () => ran(`launch xdg-open ${Quickshell.env("HOME")}\n`),
        () => {
            verify(!state.launcher, "the secondary action closes the launcher");
            verify(!ran(`xdg-open ${Quickshell.env("HOME")}/fast.txt`), "Mayús+Intro did not also open the file");
            return true;
        },
        () => type("files fast"),
        () => Files.status === "ready" && grid().count === 1 && grid().currentItem,
        () => { enter(Qt.NoModifier); return true; },
        () => ran(`launch xdg-open ${Quickshell.env("HOME")}/fast.txt`),
        // plocate exits with 1 for both: no match, and no database to read.
        () => { state.launcher = true; return type("files nothing"); },
        () => ran("plocate-answered nothing") && Files.status !== "searching",
        () => {
            verify(Files.status === "ready" && Files.results.length === 0, `no match is an empty result (${Files.status})`);
            return type("files nodb");
        },
        () => ran("plocate-answered nodb") && Files.status !== "searching",
        () => {
            verify(Files.status === "unavailable", `an unreadable index is not an empty result (${Files.status})`);
            return true;
        },
        // TR-04, calculator.
        () => { root.watchCalc = true; return type("calc 1+1"); },
        () => ran("qalc 1+1"),
        () => type("calc "),
        () => ran("qalc-answered 1+1"),
        () => pause(500),
        () => {
            verify(Calc.result === "", `an answer for an abandoned expression was shown (${Calc.result})`);
            probes.setText("");
            probes.waitForJob();
            return true;
        },
        // Leaving the mode abandons the expression too.
        () => type("calc 1+1"),
        () => ran("qalc 1+1"),
        () => type("files "),
        () => ran("qalc-answered 1+1"),
        () => pause(500),
        () => {
            verify(Calc.expression === "" && Calc.result === "", `an answer arrived after leaving the calculator (${Calc.result})`);
            probes.setText("");
            probes.waitForJob();
            return true;
        },
        () => type("calc 1+1"),
        () => ran("qalc 1+1"),
        () => type("calc 2+3"),
        () => Calc.result !== "",
        () => {
            verify(ran("qalc-answered 1+1"), "the abandoned expression was answered");
            verify(root.calcResults.join() === "5", `only the active expression's result (${root.calcResults})`);
            verify(hint().text === "Mayús+Intro · Abrir en qalc", `calc hint (${hint().text})`);
            enter(Qt.ShiftModifier);
            return true;
        },
        () => ran("qalc -i 2+3"),
        () => {
            const argv = Calc.calc.command.join(" ");
            for (const part of ["bwrap --ro-bind / /", "--tmpfs /run", `--tmpfs ${Quickshell.env("HOME")}`, "--unshare-all --die-with-parent -- qalc -t"])
                verify(argv.includes(part), `qalc runs isolated: ${part} (${argv})`);
            return true;
        },
        // The calculator history: Intro copies and remembers; an empty «calc » lists it.
        () => type("calc 2+3"),
        () => Calc.result === "5" && grid().currentItem,
        () => { enter(Qt.NoModifier); return true; },
        () => ran("wl-copy -- 5") && Calc.history.length === 1,
        () => {
            verify(Calc.history[0].expression === "2+3" && Calc.history[0].result === "5", `history entry (${JSON.stringify(Calc.history)})`);
            return type("calc ");
        },
        () => grid().state === "calc" && grid().calcHistoryShown && grid().count === 1 && grid().currentItem,
        () => {
            verify(grid().currentItem.modelData.desc === "2+3" && grid().currentItem.modelData.name === "5", "the row shows expression and result");
            verify(hint().text === "Mayús+Intro · Copiar resultado", `history hint (${hint().text})`);
            enter(Qt.ShiftModifier);
            verify(Quickshell.clipboardText === "5", `copied history result (${Quickshell.clipboardText})`);
            return true;
        },
        () => type("calc "),
        () => grid().calcHistoryShown && grid().currentItem,
        () => { enter(Qt.NoModifier); return true; },
        () => search().text === `${CortetsuConfig.actionPrefix}calc 2+3` && !grid().calcHistoryShown && Calc.expression === "2+3",
        () => { verify(state.launcher, "recovering an entry keeps the launcher open"); return true; },
        // Text case: eight spellings, Intro copies the chosen one by argv.
        () => type("caso hola mundo"),
        () => grid().state === "caso" && grid().count === 8 && grid().currentItem,
        () => {
            verify(grid().currentItem.modelData.name === "HOLA MUNDO", `first spelling (${grid().currentItem.modelData.name})`);
            grid().currentIndex = 3;
            return true;
        },
        () => grid().currentItem?.modelData?.desc === "camelCase",
        () => { enter(Qt.NoModifier); return true; },
        () => ran("wl-copy -- holaMundo"),
        () => { verify(!state.launcher, "copying a spelling closes the launcher"); return type("caso "); },
        () => grid().state === "caso" && grid().count === 0,
        // A wallpaper opens its folder.
        () => type("wallpaper "),
        () => find(launcher, "launcherWallpaperList")?.currentItem?.modelData?.path,
        () => hint().visible && hint().text === "Mayús+Intro · Abrir la carpeta",
        () => { enter(Qt.ShiftModifier); return true; },
        () => ran(`launch xdg-open ${Quickshell.env("CORTETSU_WALLPAPERS_DIR")}\n`),
        // Emoji: copies the name instead of the glyph.
        () => type("emoji cohete"),
        () => grid().state === "emoji" && grid().count === 1 && grid().currentItem,
        () => {
            verify(ran("cortetsu-emoji"), "the emoji probe runs when the provider is on");
            verify(hint().text === "Mayús+Intro · Copiar nombre", `emoji hint (${hint().text})`);
            enter(Qt.ShiftModifier);
            verify(Quickshell.clipboardText === "cohete espacio", `copied name (${Quickshell.clipboardText})`);
            verify(!state.launcher, "copying closes the launcher");
            return true;
        },
        () => type("scheme "),
        () => ran("cortetsu-scheme"),
        // An action row and an application.
        () => type("Captura de área"),
        () => grid().state === "actions" && grid().count > 0 && grid().currentItem,
        () => {
            enter(Qt.ShiftModifier);
            verify(Quickshell.clipboardText === "Captura de área", `copied action (${Quickshell.clipboardText})`);
            return true;
        },
        () => { state.launcher = true; search().text = "Mango"; return true; },
        () => grid().state === "apps" && grid().count === 1 && grid().currentItem,
        () => {
            verify(hint().text === "Mayús+Intro · Nueva ventana", `app hint (${hint().text})`);
            enter(Qt.ShiftModifier);
            return true;
        },
        () => ran("launch /bin/echo ventana-nueva"),
        () => { verify(!ran("launch /bin/echo principal"), "the entry's own new-window action ran, not its Exec"); return type(""); },
        () => grid().count === 2,
        () => {
            verify(!hint().visible, "no hint while browsing");
            verify(texts(find(launcher, "launcherCommands")).join("|").includes("Comandos|"), "quick commands are there");
            const shown = texts(find(launcher, "launcherCommands")).join("|");
            verify(shown.indexOf("Calculadora") < shown.indexOf("Buscar archivos"), `default quick-command order (${shown})`);
            return press("launcherProviderUp-files");
        },
        () => {
            const shown = texts(find(launcher, "launcherCommands")).join("|");
            return shown.indexOf("Buscar archivos") >= 0 && shown.indexOf("Buscar archivos") < shown.indexOf("Calculadora");
        },
        () => {
            for (let i = 0; i < 8; i++) press("launcherProviderUp-apps");
            return true;
        },
        () => CortetsuConfig.launcherProviderOrder[0] === "apps",
        () => {
            verify(paletteKinds() === "app,action,settings", `the palette follows the order (${paletteKinds()})`);
            verify(!find(section, "launcherProviderUp-apps").enabled, "the first provider cannot go up");
            const row = find(section, "launcherProvider-emoji");
            row.toggled(false);
            return true;
        },
        () => CortetsuConfig.launcherProvidersOff.join() === "emoji" && CortetsuConfig.saveState === "saved",
        () => pause(1200)
    ]

    function silent(text) {
        return [
            () => type(text),
            () => pause(900),
            () => {
                verify((grid()?.count ?? 0) === 0, `«${text}» gives no result (${grid()?.count})`);
                verify(!find(launcher, "launcherWallpaperList"), `«${text}» builds no wallpaper list`);
                verify(grid()?.state === "off", `«${text}» says its provider is off (${grid()?.state})`);
                return true;
            }
        ];
    }
    readonly property var disabledSteps: [
        () => CortetsuConfig.loaded && grid()?.count === 2,
        () => {
            verify(paletteKinds() === "", `the palette has no section (${paletteKinds()})`);
            verify(!Actions.list.some(action => action.command.join(" ") === "autocomplete files"), "no row leads to the files mode");
            const shown = texts(find(launcher, "launcherCommands")).join("|");
            for (const title of ["Calculadora", "Buscar archivos", "Ajustes"])
                verify(!shown.split("|").includes(title), `no quick command «${title}» (${shown})`);
            return true;
        }
    ].concat(silent("files fast"), silent("calc 2+3"), silent("emoji cohete"), silent("scheme "),
             silent("variant "), silent("caso hola"), silent("wallpaper "), silent("Captura"), [
        () => {
            for (const probe of ["plocate", "qalc", "cortetsu-emoji", "cortetsu-scheme"])
                verify(!ran(probe), `${probe} never started`);
            return true;
        }
    ])

    readonly property var steps: allOff ? disabledSteps : enabledSteps

    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            if (root.busy) return;
            if (root.step >= root.steps.length) { console.log(`SETTINGS_RUNTIME_PASS ${root.checks}`); Qt.quit(); return; }
            root.busy = true;
            try {
                if (root.steps[root.step]()) { root.step++; root.waited = 0; }
                else if (++root.waited > 200) { console.log("SETTINGS_FAIL", `step ${root.step} never became ready: ${root.steps[root.step]}`); Qt.quit(); }
            } catch (error) { console.log("SETTINGS_FAIL", `step ${root.step} threw: ${error}`); Qt.quit(); }
            root.busy = false;
        }
    }
}
"""

# Every double logs its run. The slow answers ignore SIGTERM: the launcher
# stops an outdated run, and TR-04 is about the answer that still arrives.
DOUBLES = {
    # The sandbox itself is bubblewrap's; here only what runs inside it matters.
    "bwrap": '''#!/bin/sh
while [ "$1" != -- ]; do shift; done
shift
exec "$@"
''',
    "plocate": '''#!/bin/sh
trap '' TERM
for q; do :; done
echo "plocate $q" >> "$PROBE_LOG"
[ "$q" = slow ] && sleep 1.5
if [ "$q" = nothing ]; then echo "plocate-answered $q" >> "$PROBE_LOG"; exit 1; fi
if [ "$q" = nodb ]; then echo "plocate.db: No such file or directory" >&2; echo "plocate-answered $q" >> "$PROBE_LOG"; exit 1; fi
echo "$HOME/$q.txt"
echo "plocate-answered $q" >> "$PROBE_LOG"
''',
    "qalc": '''#!/bin/sh
trap '' TERM
for q; do :; done
echo "qalc $q" >> "$PROBE_LOG"
if [ "$q" = 1+1 ]; then sleep 1.5; echo 2; else echo 5; fi
echo "qalc-answered $q" >> "$PROBE_LOG"
''',
    "cortetsu-emoji": '''#!/bin/sh
echo "cortetsu-emoji" >> "$PROBE_LOG"
echo "🚀 cohete espacio"
''',
    "cortetsu-scheme": '''#!/bin/sh
echo "cortetsu-scheme $*" >> "$PROBE_LOG"
echo '{}'
''',
    "wl-copy": '''#!/bin/sh
echo "wl-copy $*" >> "$PROBE_LOG"
''',
    "cortetsu-launch-persistent": '''#!/bin/sh
while [ "$1" != -- ]; do shift; done
shift
echo "launch $*" >> "$PROBE_LOG"
''',
}


def scenario(folder: Path, name: str, preferences: dict) -> tuple[dict, str]:
    binaries = folder / f"doubles-{name}"
    binaries.mkdir()
    for command, text in DOUBLES.items():
        (binaries / command).write_text(text, encoding="utf-8")
        (binaries / command).chmod(0o755)
    log = folder / f"probes-{name}.log"
    log.touch()
    output, home = run(folder, "providers.qml", "render", preferences=preferences, label=f"providers-{name}",
                       env={"XDG_DATA_HOME": str(folder / "xdg"), "XDG_DATA_DIRS": str(folder / "none"),
                            "PROBE_LOG": str(log), "PROVIDERS_RUN": name,
                            "CORTETSU_WALLPAPERS_DIR": str(folder / "walls"),
                            "PATH": f"{binaries}:/usr/bin:/bin"})
    failures = [line for line in output.splitlines() if "SETTINGS_FAIL" in line]
    assert not failures and "SETTINGS_RUNTIME_PASS" in output, failures or output[-3000:]
    for marker in ("TypeError", "ReferenceError", "Binding loop"):
        assert marker not in output, output
    if name == "on":
        saved = json.loads((home / "state/cortetsu/launcher-calc-history.json").read_text(encoding="utf-8"))
        assert saved == [{"expression": "2+3", "result": "5"}], saved
    return json.loads((home / ".config/cortetsu/preferences.json").read_text(encoding="utf-8")), log.read_text()


def main():
    with tempfile.TemporaryDirectory(prefix="cortetsu-launcher-providers-") as temporary:
        folder = Path(temporary)
        build_tree(folder)
        # The Settings double has no wallpaper list; this test opens one.
        shutil.copy(ROOT / "modules/CortetsuWallpapers.qml", folder / "modules")
        (folder / "providers.qml").write_text(SHELL, encoding="utf-8")
        (folder / "walls").mkdir()
        (folder / "walls/uno.png").write_bytes(b"")
        applications = folder / "xdg/applications"
        applications.mkdir(parents=True)
        (applications / "alfa.desktop").write_text(
            "[Desktop Entry]\nType=Application\nName=Alfa\nExec=/bin/true\n", encoding="utf-8")
        (applications / "mango.desktop").write_text(
            "[Desktop Entry]\nType=Application\nName=Mango\nExec=/bin/echo principal\nActions=new-window;\n"
            "[Desktop Action new-window]\nName=New Window\nExec=/bin/echo ventana-nueva\n", encoding="utf-8")
        saved, _ = scenario(folder, "on", {"schema": 1})
        assert saved["launcherProvidersOff"] == ["emoji"], saved.get("launcherProvidersOff")
        assert saved["launcherProviderOrder"][0] == "apps", saved.get("launcherProviderOrder")
        everything = ["wallpapers", "actions", "calc", "files", "emoji", "schemes", "pages", "windows", "apps"]
        _, probes = scenario(folder, "off", {"schema": 1, "launcherProvidersOff": everything})
        assert probes == "", probes
    print("PASS: launcher providers switch off with their probes and reorder; Mayús+Intro runs the secondary action; "
          "late answers for files and the calculator are dropped; the calculator history and «caso» copy by argv")


if __name__ == "__main__":
    main()
