#!/usr/bin/env python3
"""Orbital › Descubrir in an isolated offscreen Quickshell, with a fake
`cortetsu-orbital` that never touches the network.

Checks: opening the library sends no Workshop request; Descubrir lists a
page, then fills thumbnails as they stream; filters reset to page 1 and are
passed as tags; Suscribirse opens steam:// in the Steam client and the item
is followed on disk until Steam installs it, which rescans the library; an
offline answer shows the offline state with Reintentar. Downloads only show
bytes the fake "Steam" reported, never a guessed percentage.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from settings_harness import ORBITAL_QUALITY_API

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
FEATURES = Path(__file__).resolve().parent

FAKE = r"""#!/bin/sh
echo "$*" >> "$WORKSHOP_LOG"
case "$1" in
  catalog) echo '{"entries":[],"assets":[],"errors":[]}' ;;
  workshop)
    case "$2" in
      browse)
        if [ -f "$WORKSHOP_OFFLINE" ]; then
          echo '{"event":"error","code":"offline","message":"Connection refused"}'; exit 0
        fi
        echo '{"event":"page","schemaVersion":1,"page":1,"pages":3,"total":75,"stale":false,"warning":null,"items":[ {"id":"101","title":"Ocean","type":"video","compatibility":"supported","reason":"Vídeo","fileSize":1000,"subscriptions":5,"favorited":7,"timeUpdated":1796239821,"tags":["Video","Relaxing","Odd"],"installed":false,"thumbnail":""}, {"id":"102","title":"Neon","type":"web","compatibility":"unsupported","reason":"Web","fileSize":10,"subscriptions":1,"tags":["Web"],"installed":true,"thumbnail":""}]}'
        echo "{\"event\":\"thumb\",\"id\":\"101\",\"path\":\"$WORKSHOP_THUMB\"}" ;;
      status)
        n=$(grep -c "workshop status" "$WORKSHOP_LOG")
        if [ "$n" -lt 2 ]; then echo '{"event":"status","items":{"101":{"state":"downloading","bytes":400,"total":1000}}}'
        else echo '{"event":"status","items":{"101":{"state":"installed","location":"/w/101"}}}'; fi ;;
    esac ;;
esac
"""

ORBITAL = (FEATURES / "bench-orbital-library.py").read_text().split('ORBITAL = """', 1)[1].split('"""', 1)[0]
ORBITAL = ORBITAL.replace("@ORBITAL_QUALITY_API@", ORBITAL_QUALITY_API)

SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules/wallpaper"
import "services"

ShellRoot {
    id: shell
    property int failures: 0
    property int step: 0
    property int rescans: 0
    function check(ok, reason) { if (!ok) { failures++; console.log("WORKSHOP_FAIL", reason); } }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const f = find(child, name); if (f) return f; }
        return null;
    }
    function findAll(item, name) {
        const found = [];
        if (!item) return found;
        if (item.objectName === name) found.push(item);
        for (const child of item.children ?? []) for (const f of findAll(child, name)) found.push(f);
        return found;
    }
    function log() { return logView.text(); }
    FileView { id: logView; path: Quickshell.env("WORKSHOP_LOG"); blockLoading: true; watchChanges: false }
    FloatingWindow {
        implicitWidth: 1500; implicitHeight: 900; visible: true
        SteamLibrary { id: library; anchors.fill: parent; initialMonitor: "eDP-1" }
    }
    Timer {
        interval: 700; repeat: true; running: true
        onTriggered: {
            shell.step++;
            logView.reload();
            const browser = library.workshop;
            if (shell.step === 1) {
                shell.check(!shell.log().includes("workshop"), "opening the library makes no Workshop request");
                shell.check(!shell.find(library, "workshopGrid"), "Descubrir is not created until used");
                library.tab = "discover";
            } else if (shell.step === 2) {
            } else if (shell.step === 3) {
                const lines = shell.log().trim().split("\\n").filter(l => l.includes("browse"));
                const sorts = lines.map(l => l.split("--sort ")[1].split(" ")[0]).sort().join(",");
                shell.check(lines.length === 4 && sorts === "mostrecent,toprated,totaluniquesubscribers,trend", `Descubrir asks four rows with four orders (${sorts})`);
                shell.check(lines.every(l => l.includes("--page 1")) && browser.items.length === 0, "the grid of Workshop makes no request while Descubrir is shown");
                shell.check(shell.find(library, "weDiscoverRow-trend") !== null && shell.find(library, "weDiscoverRow-toprated").count === 2, "each row lists its items");
                library.tab = "workshop";
            } else if (shell.step === 4) {
                shell.check(browser?.items.length === 2, `a page is listed (${browser?.items.length})`);
                shell.check(browser?.thumbs["101"] === Quickshell.env("WORKSHOP_THUMB"), "a streamed thumbnail fills its card");
                shell.check(browser?.pages === 5 && browser.total === 75, `15 per page over Steam's total (${browser?.pages})`);
                browser.perPage = 30;
                shell.check(browser.pages === 3, "30 per page is Steam's own paging");
                browser.perPage = 10;
                browser.page = 4;
                shell.check(browser.steamPage === 2 && browser.sliceStart === 0, "page 4 of 10 is the start of Steam's second page");
                browser.page = 2;
                shell.check(browser.steamPage === 1 && browser.sliceStart === 10 && browser.items.length === 0,
                    "page 2 of 10 is a slice of the first Steam page, with nothing past its 2 items");
                browser.perPage = 15;
                browser.page = 2;
                // As in Wallpaper Engine: untick Web, «Ninguno» on genres, then tick Anime back.
                browser.toggleShown("Web");
                browser.setShown(browser.genreTags, false);
                browser.toggleShown("Anime");
                browser.toggleRequired("Customizable");
            } else if (shell.step === 5) {
            } else if (shell.step === 6) {
                const last = shell.log().trim().split("\\n").filter(l => l.includes("browse")).pop();
                shell.check(browser.page === 1, "a filter change returns to the first page");
                const args = browser.requestArgs.join(" ");
                shell.check(last.includes("--page 1") && last.includes("--exclude Web") && last.includes("--exclude Mature")
                    && last.includes("--exclude Questionable") && !last.includes("--exclude Everyone"), `only G and no Web reach the helper (${last})`);
                // Excluding the rest would still list items with no genre or rating: one tag left is required too.
                shell.check(!args.includes("--exclude Anime") && args.includes("--exclude Fantasy") && args.includes("--exclude Unspecified")
                    && args.includes("--tag Anime") && args.includes("--tag Everyone"), `a section narrowed to one tag requires it (${args})`);
                shell.check(!args.includes("--tag Scene") && !args.includes("--tag Video"), `two types left are not required (${args})`);
                shell.check(!browser.argsFor("trend", 7, 1, "", true).includes("--tag"), "Descubrir's rows require no tag");
                shell.check(args.includes("--tag Customizable") && browser.filtered, `«Mostrar solo» requires its tag (${args})`);
                shell.check(browser.requestArgs.filter(a => a === "--exclude" || a === "--tag").length <= 64, "the helper's 64-tag limit holds");
                browser.selectedId = "102";
            } else if (shell.step === 7) {
                const button = shell.find(library, "workshopSubscribe");
                shell.check(!button?.visible, "an installed item offers the library, not a subscription");
                browser.selectedId = "101";
            } else if (shell.step === 8) {
                const button = shell.find(library, "workshopSubscribe");
                shell.check(button?.visible && !button.disabled, "a supported item can be sent to Steam");
                const detail = browser.detail;
                shell.check(detail.meta === "Vídeo · 1000 B", `kind and size row (${detail.meta})`);
                shell.check(detail.extra.includes("7") && detail.extra.includes("favoritos") && detail.extra.includes("Actualizado") && detail.extra.includes("2026"), `community and update row (${detail.extra})`);
                shell.check(library.detailPanel.subscribers === 5 && library.detailPanel.title === "Ocean", "the right panel shows the selection");
                const tags = detail.tags.filter(tag => tag.filterable).length;
                const chips = detail.tags.filter(tag => !tag.filterable).length;
                shell.check(tags === 1 && chips === 2, `Relaxing filters, Video and Odd are passive (${tags}/${chips})`);
                shell.check(detail.tags.find(tag => tag.filterable)?.text === "Relajante", "the category tag shows its Spanish name");
                shell.check(shell.findAll(library, "workshopTagFilter").length === 1 && shell.findAll(library, "workshopTagChip").length === 2, "the panel draws one filter chip and two passive ones");
                library.detailPanel.tagClicked("Relajante");
                shell.check(browser.shows("Relaxing") && !browser.shows("Anime") && browser.page === 1, "a genre tag shows only that genre");
                browser.resetFilters();
                shell.check(!browser.filtered && browser.excluded.join() === "Questionable,Mature", "Restablecer returns to G only");
                browser.libraryChanged.connect(() => shell.rescans++);
                browser.subscribe(browser.selected);
            } else if (shell.step === 10) {
                shell.check(shell.log().includes("workshop status 101:1000"), "the item is followed on disk with its published size");
            } else if (shell.step === 13) {
                shell.check(browser.disk["101"]?.state === "installed", "Steam's install is detected");
                shell.check(shell.rescans === 1, `the library rescans once (${shell.rescans})`);
                shell.check(Object.keys(browser.watched).length === 0, "polling stops once installed");
                Quickshell.execDetached(["touch", Quickshell.env("WORKSHOP_OFFLINE")]);
                browser.page = 2;  // past the fixture's 2 items: an empty slice of the same Steam page
            } else if (shell.step === 14) {
                browser.refresh();
            } else if (shell.step === 15) {
                shell.check(browser.errorCode === "offline" && browser.items.length === 0, "offline is reported, not an empty list");
                console.log(shell.failures === 0 ? "WORKSHOP_PASS" : "WORKSHOP_DONE");
                Qt.quit();
            }
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-orbital-workshop-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "services/Orbital.qml").write_text(ORBITAL)
    (folder / "shell.qml").write_text(SHELL)
    (folder / "home/.config/cortetsu").mkdir(parents=True)
    (folder / "home/.config/cortetsu/preferences.json").write_text(
        '{"schema": 1, "enabledIntegrations": ["INT-PERS-02"], "integrationsRevision": 2}')
    fake = folder / "home/.local/bin/cortetsu-orbital"
    fake.parent.mkdir(parents=True)
    fake.write_text(FAKE)
    fake.chmod(0o755)
    opener = folder / "bin/xdg-open"
    opener.parent.mkdir()
    opener.write_text('#!/bin/sh\necho "open $1" >> "$WORKSHOP_LOG"\n')
    opener.chmod(0o755)
    # CortetsuProcessLauncher.openUri runs xdg-open through
    # cortetsu-launch-persistent; the double drops its options and runs the command.
    persistent = folder / "bin/cortetsu-launch-persistent"
    persistent.write_text('#!/bin/sh\nwhile [ $# -gt 0 ] && [ "$1" != "--" ]; do shift; done\nshift\nexec "$@"\n')
    persistent.chmod(0o755)
    log = folder / "log.txt"
    log.write_text("")
    thumb = folder / "thumb.img"
    thumb.write_bytes(bytes.fromhex("47494638396101000100800000ffffff00000021f90400000000002c00000000010001000002024401003b"))
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"),
           "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache"), "WORKSHOP_LOG": str(log), "WORKSHOP_THUMB": str(thumb),
           "WORKSHOP_OFFLINE": str(folder / "offline"), "PATH": f"{folder / 'bin'}:{os.environ['PATH']}",
           "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    calls = log.read_text()
    assert "WORKSHOP_PASS" in output, output[-4000:]
    assert "open steam://url/CommunityFilePage/101" in calls, calls
    for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
        assert marker not in output, output[-4000:]

print("PASS: Orbital Descubrir lists the public Workshop on demand, sends subscriptions to Steam and follows them on disk")

# Steam text is untrusted: titles, tags and descriptions never render as rich text.
# Every text of the Workshop views is a CortetsuText, whose format is PlainText unless
# a file says otherwise; none of the views does.
assert "textFormat: Text.PlainText" in (ROOT / "components/CortetsuText.qml").read_text(), "CortetsuText must default to plain text"
for name in ("WorkshopBrowser", "WeTile", "WeDetailPanel", "WeDiscoverRows", "WeSection", "WeCheck"):
    source = (ROOT / f"modules/wallpaper/{name}.qml").read_text()
    for rich in ("Text.RichText", "Text.StyledText", "Text.AutoText", "Text.MarkdownText"):
        assert rich not in source, f"{name} must not render Steam text as {rich}"
