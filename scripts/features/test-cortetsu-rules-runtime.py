#!/usr/bin/env python3
"""CortetsuRules, DecisionLog and staged contexts in Quickshell (offscreen).

What other programs answer for (do not disturb, game mode, the power profile)
are doubles that record what they are asked; nothing reaches the desktop.

Checks: a repeated event does not repeat its action; the trial of a rule says
what then runs and writes nothing itself; turning a rule off gives back only
what is still its own; a rule that would set itself off is refused; an action
from another version stays in the file, off; do not disturb not answering
leaves the rest of a context applied and says so; a context whose scene is
gone changes nothing; and the log keeps no names, can be paused and is erased.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

# `obey` false: do not disturb is asked for and never changes.
DOUBLES = {
    "CortetsuPower.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property bool hasBattery: true; property bool onBattery: false; property int percent: 80; property string profile: "balanced"\n'
                        '    property var calls: []\n    function setProfile(name: string): void { calls = calls.concat([name]); profile = name; } }\n',
    "Notifs.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property bool dnd: false; property bool obey: true; property var calls: []\n'
                  '    function setDnd(on: bool): void { calls = calls.concat([on]); if (obey) dnd = on; } }\n',
    "GameMode.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property var desired: null; property bool enabled: false\n'
                    '    function setEnabled(on: bool): void { desired = on; enabled = on; } }\n',
    "Orbital.qml": 'pragma Singleton\nimport Quickshell\nSingleton { readonly property bool hold: CortetsuContexts.orbitalHold }\n',
    "CortetsuToaster.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property var toasts: []\n'
                           '    function toast(title, message, icon, type = 0) { toasts = toasts.concat([message]); } }\n',
    "ShellState.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property var owned: []\n'
                      '    property var shellRoot: ({ policyBridge: { activation: domain => ({ enabled: owned.includes(domain) }) } }) }\n',
}

SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    function verify(value, reason) { if (!value) console.log("RULES_FAIL", reason); else checks++; }

    readonly property var steps: [
        () => CortetsuConfig.loaded && CortetsuContexts.loaded && CortetsuRules.state === "ok",
        () => {
            verify(CortetsuRules.rules.length === 1 && !CortetsuRules.rules[0].enabled && CortetsuRules.rules[0].unknown === 1, "an unknown action is kept, off");
            verify(!CortetsuRules.watching, "nothing listens without a rule on");
            const id = CortetsuRules.add("Sin cargador");
            verify(id === "rule-2", `a new rule (${id})`);
            verify(!CortetsuRules.find(id).enabled, "it is born off");
            CortetsuRules.setAction(id, "powerProfile", "power-saver");
            CortetsuRules.setAction(id, "notice", "Con batería");
            CortetsuRules.setCondition(id, "gameRunning", true, true);
            const said = CortetsuRules.simulate([id]);
            verify(said.length === 4 && said[0].run.map(a => a.kind).join() === "powerProfile,notice" && said[1].notes[0].reason === "too-soon",
                `the trial (${JSON.stringify(said)})`);
            verify(CortetsuPower.calls.length === 0 && CortetsuToaster.toasts.length === 0 && DecisionLog.entries.length === 0, "a trial writes nothing");
            verify(CortetsuRules.change(id, { enabled: true }), "it turns on");
            // The first reading after a start is not an event.
            CortetsuPower.onBattery = true; CortetsuPower.onBattery = false;
            verify(CortetsuPower.calls.length === 0 && !CortetsuRules.ready, "what was already so does not set a rule off");
            CortetsuRules.ready = true;
            return true;
        },
        () => {
            CortetsuPower.onBattery = true;
            verify(CortetsuPower.calls.join() === "power-saver" && CortetsuToaster.toasts.join() === "Con batería", `what the trial said is what ran (${CortetsuPower.calls}; ${CortetsuToaster.toasts})`);
            CortetsuPower.onBattery = false;
            CortetsuPower.onBattery = true;
            verify(CortetsuPower.calls.length === 1, "a repeated event does not repeat it");
            verify(DecisionLog.entries.some(e => e.reason === "too-soon"), "and the log says why");
            CortetsuRules.change("rule-2", { enabled: false });
            verify(CortetsuPower.profile === "balanced", "turning it off gives the profile back");
            CortetsuPower.onBattery = false;
            return true;
        },
        () => {
            // Changed by someone else meanwhile: it stays.
            CortetsuRules.last = ({});
            CortetsuRules.change("rule-2", { enabled: true });
            CortetsuPower.onBattery = true;
            CortetsuPower.profile = "performance";
            CortetsuRules.change("rule-2", { enabled: false });
            verify(CortetsuPower.profile === "performance", "a value the user changed is the user's");
            // The coordinator owns the profile: the rule leaves it.
            ShellState.owned = ["power"];
            ShellState.shellRoot = ({ policyBridge: { activation: domain => ({ enabled: ShellState.owned.includes(domain) }) } });
            CortetsuRules.last = ({}); CortetsuPower.calls = []; CortetsuPower.onBattery = false;
            CortetsuRules.change("rule-2", { enabled: true });
            CortetsuPower.onBattery = true;
            verify(CortetsuPower.calls.length === 0 && DecisionLog.last("powerProfile")?.reason === "owned", "the coordinator keeps its profile");
            CortetsuRules.change("rule-2", { enabled: false });
            ShellState.owned = [];
            // The level: only crossing it.
            CortetsuRules.change("rule-2", { trigger: "battery-low", below: 20, enabled: true });
            CortetsuRules.last = ({}); CortetsuPower.profile = "balanced";
            CortetsuPower.percent = 21; CortetsuPower.percent = 20;
            verify(CortetsuPower.calls.join() === "power-saver", `crossing the level (${CortetsuPower.calls})`);
            CortetsuRules.last = ({}); CortetsuPower.percent = 19;
            verify(CortetsuPower.calls.length === 1, "staying under it is not crossing it");
            CortetsuRules.change("rule-2", { enabled: false });
            return true;
        },
        () => {
            // A cycle is refused before it can start.
            const id = CortetsuRules.add("Vuelta");
            CortetsuRules.change(id, { trigger: "context-changed" });
            CortetsuRules.setAction(id, "context", "gaming");
            verify(!CortetsuRules.change(id, { enabled: true }) && CortetsuRules.error.includes("Vuelta"), "it would set itself off");
            verify(CortetsuRules.remove(id) && !CortetsuRules.find(id), "a rule can be removed");

            // A context asked for by a rule does not stop the automatic change.
            const by = CortetsuRules.add("Al conectar");
            CortetsuRules.setAction(by, "context", "gaming");
            CortetsuRules.change(by, { trigger: "power-connected", enabled: true });
            Notifs.obey = false;
            CortetsuPower.onBattery = false;
            verify(CortetsuContexts.activeId === "gaming" && !CortetsuContexts.manualOverride, "the rule activated Gaming");
            verify(GameMode.enabled && CortetsuContexts.orbitalHold, "the rest of the context is applied at once");
            return true;
        },
        // Do not disturb never answers: said, with the rest left as it was.
        () => CortetsuContexts.failures.length > 0,
        () => {
            verify(CortetsuContexts.failures.join() === "dnd" && CortetsuContexts.activeId === "gaming" && GameMode.enabled, `only what failed (${CortetsuContexts.failures})`);
            verify(CortetsuContexts.notice.includes("pendiente"), CortetsuContexts.notice);
            Notifs.obey = true;
            CortetsuContexts.retry("dnd");
            verify(Notifs.dnd && CortetsuContexts.failures.length === 0, "asked again, it is applied");
            CortetsuRules.change("rule-3", { enabled: false });
            verify(CortetsuContexts.activeId === "" && !Notifs.dnd && !GameMode.enabled, "turning the rule off leaves the context it brought");

            // A context whose scene is gone changes nothing.
            const copy = CortetsuContexts.duplicate("gaming");
            CortetsuContexts.update(copy, { scene: "scene-gone1" });
            const calls = Notifs.calls.length;
            verify(!CortetsuContexts.activate(copy) && CortetsuContexts.activeId === "" && Notifs.calls.length === calls, "nothing moves when the scene is gone");
            verify(CortetsuContexts.error.length > 0, "and it says so");
            return true;
        },
        () => {
            // From one context to another there is no moment without one.
            const id = CortetsuRules.add("Cambio");
            CortetsuRules.change(id, { trigger: "context-changed" });
            CortetsuRules.setAction(id, "notice", "cambio");
            CortetsuRules.setCondition(id, "context", "", false);
            CortetsuRules.change(id, { enabled: true });
            CortetsuContexts.activate("gaming");
            CortetsuToaster.toasts = [];
            CortetsuContexts.activate("university");
            verify(CortetsuContexts.activeId === "university" && !CortetsuToaster.toasts.includes("cambio"), `a switch is one change (${CortetsuToaster.toasts})`);
            CortetsuContexts.deactivate();
            verify(CortetsuToaster.toasts.includes("cambio"), `and leaving is another (${JSON.stringify(CortetsuRules.find(id))})`);
            CortetsuRules.remove(id);
            return true;
        },
        () => {
            // The log: no names nor free text, pause, export, erase.
            const text = DecisionLog.exportText();
            verify(!text.includes("Sin cargador") && !text.includes("Con batería") && text.includes("rule-2"), "identifiers only");
            DecisionLog.add("rule", "/home/persona/secreto", "título privado", "applied", "");
            verify(!DecisionLog.exportText().includes("secreto") && !DecisionLog.exportText().includes("privado"), "free text does not get in");
            const count = DecisionLog.entries.length;
            DecisionLog.paused = true; DecisionLog.add("rule", "rule-2", "dnd", "applied", "");
            verify(DecisionLog.entries.length === count, "paused");
            DecisionLog.paused = false;
            for (let i = 0; i < 300; i++) DecisionLog.add("rule", "rule-2", "dnd", "applied", "");
            verify(DecisionLog.entries.length === DecisionLog.most, "it does not grow without end");
            DecisionLog.clear([]);
            verify(DecisionLog.entries.length === 0 && DecisionLog.last("dnd") === null, "erased from every view");
            return true;
        },
        () => { console.log("RULES_PASS", root.checks); Qt.quit(); return true; }
    ]
    Timer {
        interval: 60; repeat: true; running: true
        onTriggered: {
            try { if (root.steps[root.step]()) root.step++; }
            catch (error) { console.log("RULES_FAIL", root.step, error); Qt.quit(); }
        }
    }
    Timer { interval: 25000; running: true; onTriggered: { console.log("RULES_FAIL timeout at", root.step); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-rules-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    for name, text in DOUBLES.items():
        (folder / "services" / name).write_text(text)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".config/cortetsu").mkdir(parents=True)
    (home / ".local/state/cortetsu").mkdir(parents=True)
    (home / ".config/cortetsu/preferences.json").write_text(json.dumps({"schema": 1}))
    foreign = {"id": "rule-1", "name": "De otra versión", "enabled": True, "trigger": "power-connected", "actions": [{"kind": "teleport", "value": 1}], "extra": 7}
    rules = home / ".config/cortetsu/rules.json"
    rules.write_text(json.dumps({"schema": 1, "rules": [foreign]}))
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"),
           "XDG_STATE_HOME": str(home / ".local/state"), "XDG_CACHE_HOME": str(home / ".cache")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    assert "RULES_PASS" in output and "RULES_FAIL" not in output, output
    for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
        assert marker not in output, output
    saved = json.loads(rules.read_text())
    assert saved["rules"][0] == foreign, saved
    assert [rule["name"] for rule in saved["rules"]] == ["De otra versión", "Sin cargador", "Al conectar"], saved

print("PASS: rules run what their trial says, once per event, give back what is theirs, refuse cycles, and contexts report what did not answer")
