#!/usr/bin/env python3
"""The conversation with Claude against a false `claude`, on the offscreen platform.

- nothing runs until something is asked;
- the question goes by the input, never in the arguments, and with no tools;
- the second question goes on with the session of the first;
- an answer that comes with the panel closed is announced;
- stopping, a failure and a missing program leave the question to try again.
"""
import json
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    function is(actual, expected, label) {
        if (JSON.stringify(actual) === JSON.stringify(expected)) checks++;
        else console.log("CLAUDE_FAIL", label, JSON.stringify(actual), "wanted", JSON.stringify(expected));
    }
    function said() { return CortetsuClaude.messages.map(message => message.role[0] + ":" + message.text); }
    readonly property bool idle: !CortetsuClaude.busy

    readonly property var steps: [
        [() => true, () => {
            root.is([CortetsuClaude.ask("   "), CortetsuClaude.busy], [false, false], "nothing to ask");
            root.is(CortetsuClaude.ask("uno"), true, "asked");
            root.is(CortetsuClaude.ask("otra"), false, "one at a time");
        }],
        [() => root.idle, () => {
            root.is(root.said(), ["u:uno", "c:eco uno"], "the answer");
            root.is([CortetsuClaude.session, CortetsuClaude.partial, CortetsuToaster.said.length], ["s1", "", 1], "announced with the panel closed");
            CortetsuShellState.open = true;
            CortetsuClaude.ask("dos");
        }],
        [() => root.idle, () => {
            root.is([root.said().length, CortetsuToaster.said.length], [4, 1], "not announced with it open");
            CortetsuClaude.ask("espera");
        }],
        [() => CortetsuClaude.partial.length > 0, () => CortetsuClaude.stop()],
        [() => root.idle, () => {
            root.is([root.said()[5], CortetsuClaude.error], ["c:a medias", ""], "stopping keeps what came and is no error");
            CortetsuClaude.ask("falla");
        }],
        [() => root.idle, () => {
            root.is([CortetsuClaude.error, CortetsuClaude.session, root.said()[6]], ["login", "s1", "u:falla"], "a failure keeps the session");
            CortetsuClaude.retry();
        }],
        [() => root.idle, () => {
            root.is(root.said().length, 7, "trying again does not repeat the question");
            CortetsuClaude.ask("olvida");
        }],
        [() => root.idle, () => {
            root.is([CortetsuClaude.error, CortetsuClaude.session], ["gone", ""], "a conversation the program lost is not asked for again");
            CortetsuClaude.clear();
            root.is([root.said().length, CortetsuClaude.session, CortetsuClaude.error], [0, "", ""], "another conversation");
            CortetsuClaude.ask("espera");
        }],
        [() => CortetsuClaude.partial.length > 0, () => {
            root.is(CortetsuClaude.session, "s1", "the session is known before the answer ends");
            CortetsuClaude.clear();
        }],
        [() => root.idle, () => {
            root.is([root.said(), CortetsuClaude.partial, CortetsuClaude.session], [[], "", ""], "nothing of the old one comes back");
            console.log("CLAUDE_DONE", root.checks);
            Qt.quit();
        }]
    ]
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
            if (root.step >= root.steps.length || !root.steps[root.step][0]()) return;
            root.steps[root.step++][1]();
        }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.log("CLAUDE_FAIL stopped at step", root.step); Qt.quit(); } }
}
"""

DOUBLES = {
    "modules/CortetsuShellState.qml": """pragma Singleton
import Quickshell
Singleton { property bool open: false
    function allStates() { return [{ claude: open }]; } }
""",
    "modules/CortetsuConfig.qml": """pragma Singleton
import Quickshell
Singleton { property var terminalCommand: ["true"] }
""",
    "services/CortetsuToaster.qml": """pragma Singleton
import Quickshell
Singleton { property var said: []
    function toast(title, text, icon) { said = [...said, `${title}|${text}`]; } }
""",
    "services/CortetsuProcessLauncher.qml": """pragma Singleton
import Quickshell
Singleton { function launchPersistent(command, folder, label) {} }
""",
}

FAKE = """#!/usr/bin/env python3
import json, sys, time
words = sys.stdin.read()
with open({log!r}, "a") as log:
    log.write(json.dumps([sys.argv[1:], words]) + "\\n")
def say(row): print(json.dumps(row), flush=True)
def part(text): say({{"type": "stream_event", "event": {{"type": "content_block_delta", "delta": {{"type": "text_delta", "text": text}}}}}})
say({{"type": "system", "subtype": "init", "session_id": "s1"}})
if words == "olvida":
    say({{"type": "result", "session_id": "x", "is_error": True, "errors": ["No conversation found with session ID: s1"]}})
    sys.exit(1)
if words == "falla":
    say({{"type": "result", "session_id": "bad", "is_error": True, "result": "Invalid API key. Please run /login"}})
    sys.exit(1)
if words == "espera":
    part("a medias")
    time.sleep(30)
part("eco "); part(words)
say({{"type": "result", "session_id": "s1", "is_error": False, "result": "eco " + words}})
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-claude-") as temporary:
    folder = Path(temporary)
    for name, body in DOUBLES.items():
        (folder / name).parent.mkdir(parents=True, exist_ok=True)
        (folder / name).write_text(body)
    for name in ("CortetsuClaude.qml", "ClaudeStream.js"):
        (folder / "services" / name).write_text((ROOT / "services" / name).read_text())
    (folder / "shell.qml").write_text(SHELL)
    (folder / "run").mkdir(mode=0o700)
    (folder / "state/cortetsu").mkdir(parents=True)
    (folder / "bin").mkdir()
    log = folder / "calls.log"
    fake = folder / "bin/claude"
    fake.write_text(FAKE.format(log=str(log)))
    fake.chmod(0o755)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(folder / "run"), "HOME": str(folder),
           "XDG_STATE_HOME": str(folder / "state"), "PATH": f"{folder / 'bin'}:/usr/bin", "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)

    def run() -> str:
        result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
        output = result.stdout + result.stderr
        for marker in ("CLAUDE_FAIL", "TypeError", "ReferenceError", "Unable to assign"):
            assert marker not in output, output[-4000:]
        return output

    assert "CLAUDE_DONE 13" in (output := run()), output[-4000:]

    calls = [json.loads(line) for line in log.read_text().splitlines()]
    assert [words for _, words in calls][:5] == ["uno", "dos", "espera", "falla", "falla"], calls
    for arguments, words in calls:
        assert words not in arguments, arguments
        assert arguments[arguments.index("--tools") + 1] == "" and "--strict-mcp-config" in arguments, arguments
        assert arguments[arguments.index("--setting-sources") + 1] == "", arguments
    assert "--resume" not in calls[0][0] and calls[1][0][-2:] == ["--resume", "s1"], calls[:2]

    fake.unlink()
    env["PATH"] = str(folder / "bin")
    quickshell = subprocess.run(["which", "quickshell"], capture_output=True, text=True).stdout.strip()
    missing = SHELL[:SHELL.index("    readonly property var steps")] + """    Component.onCompleted: CortetsuClaude.ask("hola")
    Timer { interval: 50; running: true; repeat: true; onTriggered: if (CortetsuClaude.error) { console.log("CLAUDE_MISSING", CortetsuClaude.error, root.said()); Qt.quit(); } }
    Timer { interval: 8000; running: true; onTriggered: { console.log("CLAUDE_FAIL no error without the program"); Qt.quit(); } }
}
"""
    (folder / "shell.qml").write_text(missing)
    result = subprocess.run([quickshell, "-p", str(folder / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    assert "CLAUDE_MISSING" in output and "CLAUDE_FAIL" not in output, output[-4000:]

print("PASS: the conversation with Claude")
