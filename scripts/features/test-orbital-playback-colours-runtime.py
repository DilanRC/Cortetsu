#!/usr/bin/env python3
"""Orbital's playback panel loads and its colour button follows the rules.

SteamPlayback runs in Quickshell (offscreen) on a copy of the shell with the
Orbital and CortetsuColours singletons replaced by doubles: no supervisor,
no renderer, no scheme is written. The button that takes the theme colours
from an animated wallpaper must only work for the wallpaper that is active
on this monitor, with a preview image, while the scheme follows the
wallpaper; and it must send exactly that preview path.
"""
import base64
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from settings_harness import ORBITAL_QUALITY_API

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

ORBITAL = """pragma Singleton
import Quickshell

Singleton {
    property bool available: true
    property var backends: [{ id: "almamu-wayland", available: true }]
    property var inspections: ({ "/w/1": { supported: true, capabilities: {} } })
    property var preferences: ({ monitors: {}, previous: {}, favorites: [], collections: {}, libraryRoots: ["/one", "/two"], playlists: {}, profiles: {} })
    property var outputs: ({})
    property var diagnostics: ({})
    property var libraryView: ({})
    function saveLibraryView(view: var): void { libraryView = view; }
    property int libraryPreviewRevision: 0
    property string previewData: ""
    function requestPreview(location: string): bool {
        previewData = "file://" + Quickshell.env("CORTETSU_TEST_GIF");
        return true;
    }
    function clearPreview(): void { previewData = ""; }
    property var libraryCatalog: ({
        key: '["/one","/two"]', assets: ["/assets"], entries: [
            { location: "/one/scene", libraryRoots: ["/one"], title: "Scene", type: "scene", almamuCandidate: true, animatedPreview: true, preview: Quickshell.env("CORTETSU_TEST_GIF") },
            { location: "/one/web", libraryRoots: ["/one"], title: "Web", type: "web", almamuCandidate: false },
            { location: "/two/video", libraryRoots: ["/two"], title: "Video", type: "video", almamuCandidate: true }
        ]
    })
    property string error: ""
    property string errorCode: ""
    property string colourState: ""
    property string colourError: ""
    property string colourPreview: ""
    property var adopted: []
    property var messages: []
    function output(monitor: string): var { return outputs[monitor] || {}; }
    function ensure(): void {}
    function retainLibrary(): void {}
    function releaseLibrary(): void {}
    function inspect(location: string): void {}
    function apply(monitor: string, selection: var): bool { return true; }
    function send(message: var): bool { messages = messages.concat([message]); return true; }
    readonly property var runningStates: ["preparing", "applying", "active", "paused"]
    function stop(monitor: string): bool { messages = messages.concat([{ op: "stop", monitor }]); return true; }
@ORBITAL_QUALITY_API@
    function adoptColours(preview: string): bool { adopted = adopted.concat([preview]); return true; }
}
""".replace("@ORBITAL_QUALITY_API@", ORBITAL_QUALITY_API)

COLOURS = """pragma Singleton
import Quickshell

Singleton { property string origin: "wallpaper" }
"""

SHELL = """import QtQuick
import Quickshell
import "modules"
import "modules/wallpaper"
import "services"

ShellRoot {
    id: shell
    property int failures: 0
    function check(ok, reason) { if (!ok) { failures++; console.log("COLOURS_FAIL", reason); } }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const found = find(child, name); if (found) return found; }
        return null;
    }

    FloatingWindow {
        width: 900; height: 900; visible: true
        SteamPlayback {
            id: panel
            width: 860
            monitor: "eDP-1"
            assets: "/assets"
            entry: ({ location: "/w/1", title: "Uno", type: "scene", preview: "/w/1/preview.gif", properties: {} })
        }
    }

    FloatingWindow {
        width: 1200; height: 800; visible: true
        SteamLibrary { id: library; anchors.fill: parent; initialMonitor: "eDP-1" }
    }

    Timer {
        id: previewCheck
        interval: 300
        onTriggered: {
            const animation = shell.find(library, "orbitalAnimatedPreview");
            shell.check(animation?.status === Image.Ready && animation.frameCount === 2,
                "safely supplied GIF data decodes both frames");
            library.visible = false;
            shell.check(Orbital.previewData === "" && !library.animatePreview,
                "hiding Studio releases the animation and its data");
            console.log(shell.failures === 0 ? "COLOURS_PASS" : "COLOURS_DONE");
            Qt.quit();
        }
    }

    Timer {
        interval: 300; running: true
        onTriggered: {
            shell.check(library.filtered.length === 3, "studio starts with all entries");
            library.folder = "/one";
            shell.check(library.filtered.length === 2, "folder scopes the catalog");
            library.compatibleOnly = true;
            shell.check(library.filtered.length === 1 && library.filtered[0].type === "scene",
                "compatibility and folder filters combine");
            Orbital.preferences = Object.assign({}, Orbital.preferences, { favorites: ["/two/video"] });
            library.showFavorites();
            shell.check(library.filtered.length === 1 && library.filtered[0].type === "video",
                "opening favorites clears conflicting filters");
            library.folder = "/two";
            library.compatibleOnly = true;
            shell.check(library.filtered.length === 1, "compatible favorite is visible with engine");
            Orbital.backends = [];
            shell.check(library.filtered.length === 0, "an unavailable backend has no playable entries");
            Orbital.preferences = Object.assign({}, Orbital.preferences, { libraryRoots: ["/one"] });
            shell.check(library.folder === "", "removing the selected folder clears its filter");

            Orbital.preferences = Object.assign({}, Orbital.preferences, {
                libraryRoots: ["/one", "/two"],
                collections: { cycle: ["/one/scene", "/one/web", "/two/video"] },
                playlists: { [library.monitor]: { interval: 600, enabled: false, shuffle: false, entries: [
                    { location: "/two/video", fps: 60, properties: {} }
                ] } }
            });
            Orbital.backends = [{ id: "almamu-wayland", available: true }];
            Orbital.outputs = ({ [library.monitor]: { state: "active", selection: {
                location: "/one/scene", fps: 90, properties: { tint: 1 }
            } } });
            library.collection = "cycle";
            library.rotateCollection();
            const rotation = Orbital.messages[Orbital.messages.length - 1];
            shell.check(rotation?.op === "playlist-collection" && rotation.name === "cycle"
                && rotation.assets === "/assets" && rotation.monitor === library.monitor,
                "rotation sends a bounded request for the monitor and collection");
            Orbital.outputs = ({});

            const button = shell.find(panel, "orbitalColours");
            shell.check(button !== null, "the colour button exists");
            shell.check(button.disabled, "stopped on this monitor: no colours to take");

            Orbital.outputs = ({ "eDP-1": { state: "active", selection: { location: "/w/1" } } });
            shell.check(!button.disabled, "active here, with a preview and a wallpaper scheme: offered");
            button.clicked();
            shell.check(JSON.stringify(Orbital.adopted) === JSON.stringify(["/w/1/preview.gif"]),
                `sends exactly the preview path (${JSON.stringify(Orbital.adopted)})`);

            Orbital.outputs = ({ "eDP-1": { state: "active", selection: { location: "/w/other" } } });
            shell.check(button.disabled, "another wallpaper is the one playing: not offered");

            Orbital.outputs = ({ "eDP-1": { state: "active", selection: { location: "/w/1" } } });
            CortetsuColours.origin = "manual";
            shell.check(button.disabled && button.tooltipText.includes("Esquema según el fondo"),
                `a manual scheme names the switch to turn on (${button.tooltipText})`);
            CortetsuColours.origin = "wallpaper";

            CortetsuConfig.smartScheme = false;
            shell.check(button.disabled, "Smart scheme off: not offered");
            CortetsuConfig.smartScheme = true;

            panel.entry = ({ location: "/w/1", title: "Uno", type: "scene", preview: null, properties: {} });
            shell.check(button.disabled && button.tooltipText.includes("portada"), "no preview image: not offered, and says why");

            panel.entry = ({ location: "/w/1", title: "Uno", type: "scene", preview: "/w/1/preview.gif", properties: {} });
            // A result belongs to the wallpaper it was asked for.
            Orbital.colourState = "applied"; Orbital.colourPreview = "/w/1/preview.gif";
            shell.check(button.icon === "check", "this wallpaper's colours applied: marked");
            Orbital.colourPreview = "/w/other/preview.gif";
            shell.check(button.icon === "palette", "another wallpaper's result is not shown here");
            Orbital.colourState = "refused";
            shell.check(!button.tooltipText.includes("a mano"), "nor its refusal");

            Orbital.colourState = "busy";
            shell.check(button.disabled && button.label.includes("Aplicando"), "a request in flight blocks a second one");

            library.selectedPath = "/one/scene";
            library.animatePreview = true;
            previewCheck.start();
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-orbital-colours-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "services/Orbital.qml").write_text(ORBITAL)
    (folder / "services/CortetsuColours.qml").write_text(COLOURS)
    (folder / "shell.qml").write_text(SHELL)
    config = folder / "home/.config/cortetsu"
    config.mkdir(parents=True)
    (config / "preferences.json").write_text(json.dumps({"schema": 1, "smartScheme": True}))
    preview = folder / "fixture.gif"
    preview.write_bytes(base64.b64decode("R0lGODlhAgACAPAAAP8AAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQACAAAACwAAAAAAgACAAACAoRRACH5BAAIAAAALAAAAAACAAIAgAAA/wAAAAIChFEAOw=="))
    env = {**os.environ, "CORTETSU_TEST_GIF": str(preview), "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"),
           "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=60)
    output = result.stdout + result.stderr
    assert "COLOURS_PASS" in output, (result.returncode, output)
    for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
        assert marker not in output, output

print("PASS: Orbital Studio folder, compatibility, favorites and rotation respect engine availability and monitor settings")
print("PASS: Orbital's colour button is offered only for the wallpaper playing here, with a preview, while the scheme follows the wallpaper, and sends that preview")
