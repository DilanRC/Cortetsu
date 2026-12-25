"""Which player Cortetsu follows, with MPRIS replaced by plain objects.

- the one that plays, the chosen default first; when both stop, the last one
  that played, even if the turn passed between two without a silence;
- what the Hub shows is a track that plays or that stopped just now: a tab
  paused hours ago does not appear because another player closed;
- one chosen by hand stays until it closes.
"""
import os
import re
import subprocess
import tempfile
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[2] / "cortetsu/services/Players.qml"
text = SOURCE.read_text(encoding="utf-8")
assert "Caelestia" not in text and "Quickshell.Services.Mpris" in text
for contract in ("property MprisPlayer manualActive", "getIdentity", "getArtUrl", 'target: "mpris"'):
    assert contract in text, contract

SHELL = """import QtQuick
import Quickshell
import "services"
import "modules"
ShellRoot {
    id: root
    property int checks: 0
    component Player: QtObject {
        property string identity
        property bool isPlaying: false
        property int playbackState: isPlaying ? 1 : 0
        property string trackTitle: identity + " song"
        property string trackArtist: ""
        property string trackArtUrl: ""
        property var metadata: ({})
    }
    Player { id: spotify; identity: "Spotify" }
    Player { id: browser; identity: "Browser" }
    Player { id: radio; identity: "Radio" }
    function is(actual, expected, label) {
        if (actual === expected) checks++;
        else console.log("PLAYERS_FAIL", label, "got", actual?.identity ?? actual, "wanted", expected?.identity ?? expected);
    }
    Timer {
        interval: 50; running: true
        onTriggered: {
            FakeMpris.values = [browser, spotify];
            root.is(Players.active, spotify, "nothing plays: the default player");
            root.is(Players.track, null, "nothing has played: nothing to show");
            spotify.isPlaying = true;
            root.is(Players.active, spotify, "the one that plays");
            root.is(Players.track.title, "Spotify song", "its track");
            browser.isPlaying = true;
            root.is(Players.active, spotify, "both play: the default");
            spotify.isPlaying = false;
            root.is(Players.active, browser, "the turn passes");
            browser.isPlaying = false;
            root.is(Players.active, browser, "both stopped: the last that played");
            root.is(Players.track?.playing, false, "paused just now: still shown");
            spotify.isPlaying = true;
            root.is(Players.active, spotify, "back to the first");
            FakeMpris.values = [browser];
            root.is(Players.active, browser, "the first closed while playing");
            root.is(Players.track, null, "an old paused tab is not shown");
            FakeMpris.values = [browser, spotify];
            spotify.isPlaying = false;
            FakeMpris.values = [radio, browser, spotify];
            radio.isPlaying = true;
            browser.isPlaying = true;
            root.is(Players.active, radio, "the first of two that play");
            FakeMpris.values = [browser, spotify];
            root.is(Players.active, browser, "one closes, the other goes on");
            browser.isPlaying = false;
            root.is(Players.active, browser, "and is the last that played, not the default");
            Players.manualActive = browser;
            root.is(Players.active, browser, "chosen by hand");
            FakeMpris.values = [];
            root.is(Players.active, null, "all closed");
            root.is(Players.track, null, "and nothing to show");
            console.log("PLAYERS_DONE", root.checks);
            Qt.quit();
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-players-") as temporary:
    root = Path(temporary)
    for name in ("services", "modules"):
        (root / name).mkdir()
    fake = text.replace("import Quickshell.Services.Mpris\n", "").replace("Mpris.players.values", "FakeMpris.values")
    fake = re.sub(r"\bMprisPlayer\b", "QtObject", fake).replace("MprisPlaybackState.Playing", "1")
    (root / "services/Players.qml").write_text(fake)
    (root / "services/FakeMpris.qml").write_text(
        "pragma Singleton\nimport QtQml\nimport Quickshell\nSingleton { property list<QtObject> values }\n")
    (root / "services/CortetsuToaster.qml").write_text(
        "pragma Singleton\nimport Quickshell\nSingleton { function toast(...args) {} }\n")
    (root / "modules/CortetsuConfig.qml").write_text(
        'pragma Singleton\nimport Quickshell\nSingleton { property string defaultPlayer: "Spotify"; '
        "property var playerAliases: []; property bool toastNowPlaying: false }\n")
    (root / "modules/CortetsuShortcut.qml").write_text(
        "import QtQml\nQtObject { property string name; signal pressed() }\n")
    (root / "run").mkdir(mode=0o700)
    (root / "shell.qml").write_text(SHELL)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(root / "run"),
           "HOME": str(root), "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(root / "shell.qml")], env=env, capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    assert "PLAYERS_DONE" in output, output[-4000:]
    for marker in ("PLAYERS_FAIL", "TypeError", "ReferenceError", "Unable to assign"):
        assert marker not in output, output[-4000:]

print("PASS: Cortetsu follows the player that sounds, or the last that did")
