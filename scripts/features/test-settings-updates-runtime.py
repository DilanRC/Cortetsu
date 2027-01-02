#!/usr/bin/env python3
"""Runtime check of Ajustes › Actualizar el sistema without a terminal.

The real UpdatesSection, UpdatesProgress and SystemUpgrade run inside
Quickshell (offscreen) with doubles on PATH: `pkexec` records what it is
asked and answers like the root helper would, `cortetsu-system-update`
answers setup-state/plan/history/advisories, and every terminal a shell
could open records itself. The scenario writes the states the system unit
publishes, as the real unit does, and presses the real buttons.

It proves, in order:
- the first «Actualizar todo» installs and starts in one pkexec
  (`<self> install all`) and says so before;
- progress, the steps, the AUR phase and its log show in Ajustes;
- «Cancelar» asks for confirmation, runs `pkexec <helper> cancel` once, and
  a cancelled state is shown as such; it is disabled while pacman installs;
- with the helper current, it runs `pkexec <helper> start-all`;
- a finished run names what needs a reboot and a new session;
- the lists and the history reload once per finished run in which the
  repositories changed (a cancel after them included), not on every
  re-read of status.json, and not after a failure that changed nothing;
- a refused authorization and an offline failure say so;
- no terminal, sudo or yay was started by the shell at any point.
"""
import os
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from settings_harness import build_tree, run  # noqa: E402

SHELL = r"""import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import Quickshell.Io
import "modules"
import "modules/settings/sections"
import "services"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    readonly property string fixtures: Quickshell.env("SETTINGS_FIXTURES")

    TestEvent { id: events }
    Window {
        id: window
        width: 980; height: 2400; visible: true
        UpdatesSection { id: section; width: parent.width }
    }
    FileView { id: writer; printErrors: false }
    property real markedAt: 0
    property int marked: 0
    FileView { id: historyLog; path: `${root.fixtures}/history.log`; printErrors: false; watchChanges: true; onFileChanged: reload() }
    FileView { id: pkexecLog; path: `${root.fixtures}/pkexec.log`; printErrors: false; watchChanges: true; onFileChanged: reload() }

    function verify(value, reason) { if (!value) { console.log("SETTINGS_FAIL", reason); Qt.quit(); return false; } checks++; return true; }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        const children = item.children ?? [];
        for (let i = 0; i < children.length; ++i) {
            const found = find(children[i], name);
            if (found) return found;
        }
        return null;
    }
    function get(name) { return find(section, name); }
    function detail(name) { return find(get(name), "rowDetail")?.text ?? ""; }
    function click(name) {
        const button = find(get(name), "action");
        events.mouseClick(button, button.width / 2, button.height / 2, Qt.LeftButton, Qt.NoModifier, -1);
    }
    // On disk before going on: what comes next reads it, or writes another with this same view.
    function write(file, text) { writer.path = `${root.fixtures}/${file}`; writer.setText(text); writer.waitForJob(); }
    function publish(fields) {
        const base = { state: "running", mode: "all", phase: "sync", percent: 0, packages: [{ name: "linux", size: 10 }],
            download: 10, bytes: 0, speed: 0, step: [0, 0], current: "", pacnew: [], reboot: [], relogin: [], aur: [],
            warnings: [], error: "", log: [], cancellable: true, cancelling: false,
            steps: { repo: "running", aur: "pending", flatpak: "pending" }, updated_ms: Date.now() };
        write("status.json", JSON.stringify(Object.assign(base, fields)));
    }
    function historyCalls() { historyLog.reload(); return historyLog.text().trim().split("\n").filter(Boolean).length; }
    function calls() { pkexecLog.reload(); return pkexecLog.text().trim().split("\n").filter(Boolean); }

    FileView { id: probeLog; path: `${root.fixtures}/probe.log`; printErrors: false; watchChanges: true; onFileChanged: reload() }
    FileView { id: advisoriesLog; path: `${root.fixtures}/advisories.log`; printErrors: false; watchChanges: true; onFileChanged: reload() }
    function lines(view) { view.reload(); return view.text().trim().split("\n").filter(Boolean); }

    // [condition, action]: the action runs once the condition holds.
    readonly property var steps: [
        // Switches flipped while their question is still out.
        [() => get("updatesAdvisories").loaded, () => write("slow", "1")],
        [() => true, () => { section.check(); get("updatesAdvisories").load(true); }],
        [() => lines(probeLog).length === 1 && lines(advisoriesLog).length === 2, () => {
            CortetsuConfig.setIntegrationEnabled("INT-DEV-05", false);
            CortetsuConfig.setIntegrationEnabled("INT-DEV-07", false);
            CortetsuConfig.setIntegrationEnabled("INT-DEV-07", true);
        }],
        [() => section.checkState !== "running" && get("updatesAdvisories").loaded, () => {
            verify(section.checkState === "ready", `the check starts again without the AUR: ${section.checkState} ${section.checkError}`);
            verify(lines(probeLog)[1]?.endsWith("--skip-aur"), "asked again without the AUR: " + lines(probeLog));
            verify(get("updatesAdvisories").error === "", "a stopped reader is not an error: " + get("updatesAdvisories").error);
            CortetsuConfig.setIntegrationEnabled("INT-DEV-05", true);
            verify(section.checkState === "idle", "with the AUR on, nothing has been checked yet");
            verify(detail("updateAll").indexOf("yay no está instalado") < 0, "nobody looked for yay yet");
        }],
        [() => SystemUpgrade.selfPath === "/fake/self" && !SystemUpgrade.ready, () => {
            verify(detail("updateAll").indexOf("La primera vez instala el actualizador") >= 0, "the first run says it installs");
            verify(detail("updateAll").indexOf("una sola contraseña") >= 0, "one password");
            verify(!get("upgradeProgress").visible, "no progress before a run");
            click("updateAll");
        }],
        [() => SystemUpgrade.startState === "running", () => {
            verify(calls()[0] === "/fake/self install all", "install and start in one pkexec: " + calls()[0]);
            publish({ phase: "download", percent: 30, bytes: 4 });
        }],
        [() => SystemUpgrade.status?.phase === "download", () => {
            verify(get("upgradeProgress").visible, "the progress shows");
            verify(get("upgradeProgress").title === "Actualizando el sistema", "running title");
            verify(get("cancelUpgrade").visible && find(get("cancelUpgrade"), "action").enabled, "cancel offered");
            publish({ phase: "install", percent: 60, cancellable: false, step: [1, 1], current: "Actualizando linux" });
        }],
        [() => SystemUpgrade.status?.phase === "install", () => {
            verify(!SystemUpgrade.cancellable, "no cancel while pacman installs");
            verify(detail("cancelUpgrade").indexOf("pacman está instalando") >= 0, "says why it cannot cancel");
            publish({ phase: "aur", percent: 70, current: "==> Compilando quickshell-git",
                      steps: { repo: "done", aur: "running", flatpak: "pending" },
                      log: ["Actualizando linux", ":: compilando quickshell-git", "==> Compilando quickshell-git"] });
        }],
        [() => SystemUpgrade.status?.phase === "aur", () => {
            verify(get("upgradeSteps").text === "Repositorios: hecho · AUR: en curso · Flatpak: pendiente", "steps: " + get("upgradeSteps").text);
            verify(get("upgradeLog").visible && get("upgradeLog").count === 3, "the log shows its lines");
            verify(SystemUpgrade.cancellable, "cancellable between AUR requests");
            click("cancelUpgrade");
        }],
        [() => get("cancelUpgrade").armed, () => {
            verify(calls().length === 1, "the first press only arms the cancel");
            click("cancelUpgrade");
        }],
        [() => calls().length === 2, () => {
            verify(calls()[1] === "/fake/helper cancel", "cancel through the helper: " + calls()[1]);
            root.marked = historyCalls();
            publish({ state: "cancelled", phase: "cancelled", percent: 0, cancellable: false, started_ms: 1,
                      steps: { repo: "done", aur: "cancelled", flatpak: "cancelled" },
                      error: "Cancelada: los repositorios quedaron actualizados; lo que faltaba de AUR o Flatpak no se instaló" });
        }],
        // Its one reload is counted once it got to the log.
        [() => SystemUpgrade.status?.state === "cancelled" && historyCalls() > root.marked, () => {
            verify(get("upgradeProgress").title === "Actualización cancelada", "cancelled title");
            verify(!get("cancelUpgrade").visible, "no cancel once over");
            verify(section.handledRun === "1:cancelled", "a cancel after the repositories refreshes: " + section.handledRun);
            root.marked = historyCalls();
            root.markedAt = Date.now();
            // The unit re-publishes the same finished state: no new reload.
            publish({ state: "cancelled", phase: "cancelled", percent: 0, cancellable: false, started_ms: 1, updated_ms: 42,
                      steps: { repo: "done", aur: "cancelled", flatpak: "cancelled" }, error: "x" });
        }],
        [() => SystemUpgrade.status?.updated === 42 && Date.now() - root.markedAt > 1500, () => {
            verify(historyCalls() === root.marked, `history reloaded on a re-read: ${historyCalls()} vs ${root.marked}`);
            write("setup.json", JSON.stringify({ ready: true, installed: true, self: "/fake/self" }));
        }],
        [() => true, () => SystemUpgrade.refresh()],
        [() => SystemUpgrade.ready, () => {
            verify(detail("updateAll").indexOf("La primera vez") < 0, "no install note once current");
            click("updateAll");
        }],
        [() => calls().length === 3, () => {
            verify(calls()[2] === "/fake/helper start-all", "start-all through the helper: " + calls()[2]);
            // What pacman's log says after it: snap-pac's snapshots and a new configuration.
            write("history.json", JSON.stringify({ boot_ms: Date.parse("2026-12-24T07:00:00-06:00"), boot_menu: true, pacnew: ["/etc/locale.gen.pacnew"], error: "", transactions: [
                { started: "2026-12-24T09:00:00-0600", finished: "2026-12-24T09:01:00-0600", command: "Ajustes", result: "completed", before: 593, after: 594, reboot: ["linux"],
                  changes: [{ op: "upgraded", name: "linux", from: "1-1", to: "2-1" }] },
                { started: "2026-12-20T09:00:00-0600", finished: "2026-12-20T09:01:00-0600", command: "pacman -S foo", result: "completed", before: 591, after: 592, reboot: [],
                  changes: [{ op: "installed", name: "foo", from: "", to: "1-1" }] }] }));
            publish({ state: "done", phase: "done", percent: 100, cancellable: false, reboot: ["linux"], started_ms: 2,
                      relogin: ["hyprland"], steps: { repo: "done", aur: "done", flatpak: "done" } });
        }],
        [() => SystemUpgrade.status?.state === "done", () => {
            verify(get("upgradeProgress").title === "Actualización terminada", "done title");
            verify(get("upgradeRelogin").visible && get("upgradeRelogin").text.indexOf("hyprland") >= 0, "new session named");
            write("pkexec-mode", "denied");
        }],
        [() => get("updatesHistory").transactions.length === 2, () => {
            const history = get("updatesHistory");
            verify(detail("historyEntry") === "1 actualizado · instantánea 593", "the snapshot before it: " + detail("historyEntry"));
            verify(get("historyReboot").visible && detail("historyReboot").endsWith("linux"), "what waits for a reboot: " + detail("historyReboot"));
            verify(get("historyPacnew").visible && detail("historyPacnew").indexOf("/etc/locale.gen.pacnew") >= 0, "what is left to review");
            verify(!get("historyUndo").visible, "the way back is inside its transaction");
            get("historyEntry").clicked();
        }],
        [() => get("historyUndo").visible, () => {
            verify(detail("historyUndo").indexOf("593") >= 0 && detail("historyUndo").indexOf("GRUB") >= 0, "how to go back: " + detail("historyUndo"));
            click("historyUndo");
        }],
        [() => get("updatesHistory").copied !== "", () => {
            verify(get("updatesHistory").copied === "sudo snapper -c root undochange 593..594", "copied, never run: " + get("updatesHistory").copied);
            verify(calls().length === 3, "going back asks for nothing by itself");
            get("updatesHistory").expanded = "2026-12-20T09:00:00-0600";
        }],
        [() => !get("historyUndo").visible, () => verify(detail("historyEntry") !== "", "an older one has its snapshot, but undoing it alone would mix versions")],
        [() => true, () => click("updateRepo")],
        [() => SystemUpgrade.startState === "denied", () => {
            verify(calls()[3] === "/fake/helper start", "repositories only: " + calls()[3]);
            verify(detail("updateAll").indexOf("Autorización rechazada") >= 0, "a refusal is said");
            publish({ state: "failed", phase: "failed", percent: 0, cancellable: false,
                      steps: { repo: "failed", aur: "pending", flatpak: "pending" },
                      error: "No se pudieron sincronizar las bases de datos: failed to retrieve some files. ¿Hay conexión a internet?" });
        }],
        [() => SystemUpgrade.status?.state === "failed", () => {
            verify(get("upgradeProgress").title === "La actualización falló", "failed title");
            verify(section.handledRun === "2:done", "a failure that changed nothing refreshes nothing: " + section.handledRun);
            console.log("UPDATES_RUNTIME_PASS", root.checks);
            Qt.quit();
        }]
    ]
    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            if (root.step >= root.steps.length) return;
            const [ready, act] = root.steps[root.step];
            if (!ready()) return;
            root.step++;
            act();
        }
    }
    Timer { interval: 30000; running: true; onTriggered: { console.log("SETTINGS_FAIL", "stuck at step " + root.step); Qt.quit(); } }
}
"""

FAKES = {
    "pkexec": """#!/bin/sh
printf '%s\\n' "$*" >> "$SETTINGS_FIXTURES/pkexec.log"
[ "$(cat "$SETTINGS_FIXTURES/pkexec-mode" 2>/dev/null)" = denied ] && exit 126
case "$2" in cancel) echo '{"state":"cancelling"}' ;; *) echo '{"state":"started"}' ;; esac
""",
    "cortetsu-system-update": """#!/bin/sh
case "$1" in
setup-state) cat "$SETTINGS_FIXTURES/setup.json" ;;
plan) echo '{"packages":[],"download":0,"error":""}' ;;
history) echo x >> "$SETTINGS_FIXTURES/history.log"; cat "$SETTINGS_FIXTURES/history.json" 2>/dev/null || echo '{"transactions":[],"error":""}' ;;
advisories) echo x >> "$SETTINGS_FIXTURES/advisories.log"; [ -e "$SETTINGS_FIXTURES/slow" ] && sleep 0.6
    echo '{"advisories":[],"checked_ms":0,"stale":false,"error":""}' ;;
*) echo "unexpected $*" >> "$SETTINGS_FIXTURES/forbidden.log"; exit 2 ;;
esac
""",
    "cortetsu-system-updates": """#!/bin/sh
echo "$*" >> "$SETTINGS_FIXTURES/probe.log"; [ -e "$SETTINGS_FIXTURES/slow" ] && sleep 0.6
yay=true; case "$*" in *--skip-aur*) yay=false ;; esac
echo '{"repo":[],"aur":[],"flatpak":[],"repoError":"","aurError":"","flatpakError":"","hasYay":'$yay',"hasFlatpak":true}'
""",
}
# Anything the shell could use to open a terminal or reach root on its own.
FORBIDDEN = ["kitty", "foot", "alacritty", "wezterm", "ghostty", "xterm", "konsole", "sudo", "yay", "paru",
             "pacman", "cortetsu-launch-persistent", "app2unit", "uwsm"]

with tempfile.TemporaryDirectory(prefix="cortetsu-updates-") as temporary:
    folder = Path(temporary)
    build_tree(folder)
    service = folder / "services/SystemUpgrade.qml"
    text = service.read_text(encoding="utf-8")
    for literal, env in (('"/run/cortetsu-update/status.json"', "UPDATES_FAKE_STATUS"),
                         ('"/usr/local/libexec/cortetsu/cortetsu-system-update"', "UPDATES_FAKE_HELPER")):
        assert text.count(literal) == 1, literal
        text = text.replace(literal, f'Quickshell.env("{env}")')
    service.write_text(text, encoding="utf-8")
    (folder / "shell.qml").write_text(SHELL, encoding="utf-8")
    fakes = folder / "fakebin"
    fakes.mkdir()
    for name, body in FAKES.items():
        (fakes / name).write_text(body, encoding="utf-8")
        (fakes / name).chmod(0o755)
    for name in FORBIDDEN:
        (fakes / name).write_text(f'#!/bin/sh\necho "{name} $*" >> "$SETTINGS_FIXTURES/forbidden.log"\n', encoding="utf-8")
        (fakes / name).chmod(0o755)
    home = folder / "home-updates"
    fixtures = home / "fixtures"
    env = {"PATH": f"{fakes}:{home / 'bin'}:{os.environ['PATH']}",
           "UPDATES_FAKE_STATUS": str(fixtures / "status.json"), "UPDATES_FAKE_HELPER": "/fake/helper"}
    # run() creates the fixtures folder; the setup answer must exist before
    # the shell asks, so the double writes a default when it is missing.
    (fakes / "cortetsu-system-update").write_text(FAKES["cortetsu-system-update"].replace(
        'setup-state) cat', 'setup-state) [ -e "$SETTINGS_FIXTURES/setup.json" ] || '
        'echo \'{"ready":false,"installed":false,"self":"/fake/self"}\' > "$SETTINGS_FIXTURES/setup.json"; cat'),
        encoding="utf-8")
    output, home = run(folder, "shell.qml", "updates", label="updates", env=env, timeout=60,
                       preferences={"schema": 1, "integrationsRevision": 2,
                                    "enabledIntegrations": ["INT-DEV-05", "INT-DEV-06", "INT-DEV-07"]})
    assert "UPDATES_RUNTIME_PASS" in output, output
    forbidden = home / "fixtures/forbidden.log"
    assert not forbidden.exists(), forbidden.read_text()
    checks = next(line.split()[-1] for line in output.splitlines() if "UPDATES_RUNTIME_PASS" in line)
    print(f"PASS: Ajustes › Actualizar el sistema: {checks} checks; install+start in one pkexec, progress, AUR log, "
          "safe cancel, start-all, reboot/new session, refusal and offline shown; no terminal, sudo or yay")
