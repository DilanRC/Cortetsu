//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-session-fixture
//@ pragma Env XDG_STATE_HOME=/nonexistent/cortetsu-session-state
import QtQuick
import Quickshell
import "services"

// 7.0 P01.04: asking for sleep is not sleeping. The real CortetsuSession with
// `sleepCommand` replaced, so systemctl is never run: one request in flight at
// most, a refusal and a silence are told apart from a sleep, a repeated
// PrepareForSleep changes nothing and none of them asks for another mode.
ShellRoot {
    id: root
    property var failures: []
    property int refused: 0
    property int woke: 0
    property int step: 0
    property string script: "true"
    function verify(value: bool, reason: string): void { if (!value) failures.push(`${reason} (state «${CortetsuSession.sleepState}», refused ${refused})`); }

    Connections {
        target: CortetsuSession
        function onSleepFailed(mode: string): void { root.refused++; root.verify(mode === "suspend", `the failed mode is the one asked for, not ${mode}`); }
        function onResumed(): void { root.woke++; }
    }

    function ask(script: string): bool {
        root.script = script;
        for (const mode of ["suspend", "hibernate"])
            CortetsuSession.modes[mode].probe.answer = "yes";
        return CortetsuSession.request("suspend");
    }

    readonly property var steps: [
        () => {
            CortetsuSession.sleepCommand = verb => [root.script];
            CortetsuSession.sleepAnswerMs = 400;
            verify(ask("true") && CortetsuSession.sleepState === "requested", "a request is only a request");
            verify(!CortetsuSession.request("suspend") && !CortetsuSession.request("hibernate"), "a second one is not sent");
            CortetsuSession.prepareForSleep(true);
            CortetsuSession.prepareForSleep(true);
            verify(CortetsuSession.sleepState === "preparing" && !CortetsuSession.request("hibernate"), "logind is on it");
            CortetsuSession.prepareForSleep(false);
            verify(!CortetsuSession.sleepInFlight && woke === 1 && refused === 0, "awake again");
            verify(ask("false"), "a refused one is sent");
            return true;
        },
        () => refused === 1,
        () => { verify(!CortetsuSession.sleepInFlight, "a refusal ends the request"); return ask("true"); },
        () => refused === 2,
        () => { verify(!CortetsuSession.sleepInFlight, "a silence ends the request"); CortetsuSession.prepareForSleep(true); return true; },
        // A wake nobody announced must not refuse every later sleep.
        () => !CortetsuSession.sleepInFlight,
        () => { verify(refused === 2, "nor count as a refusal"); return true; }
    ]

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            if (root.steps[root.step]())
                root.step++;
            if (root.step < root.steps.length && root.failures.length === 0)
                return;
            if (root.failures.length > 0)
                console.error("SESSION_SLEEP_FAIL", root.failures.join(" | "));
            else
                console.log("SESSION_SLEEP_PASS");
            Qt.quit();
        }
    }
    Timer { interval: 6000; running: true; onTriggered: { console.error("SESSION_SLEEP_FAIL stuck at", root.step); Qt.quit(); } }
}
