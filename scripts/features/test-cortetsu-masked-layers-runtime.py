#!/usr/bin/env python3
"""CortetsuRoundedImage and CortetsuGrain hold their mask layer only while shown.

Each instance used to keep a permanent `layer.enabled` mask texture, so a page
of Wallhaven/Workshop/Steam tiles held one per tile whether it was on screen or
not. The real components run offscreen: with `visible: false` no layer exists,
with `visible: true` it does, and the rounded image is still clipped to its
corners (mask radius, maskEnabled and maskSource wired). Pixels are not read:
offscreen, Qt's software renderer paints a MultiEffect black.
"""
import json
import struct
import tempfile
import zlib
from pathlib import Path

from settings_harness import build_tree, run

def _png() -> bytes:
    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    row = b"\x00" + b"\xff\x00\x00\xff"
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(row)) + chunk(b"IEND", b""))


PNG = _png()

SHELL = r"""import QtQuick
import QtQuick.Window
import Quickshell
import "components"

ShellRoot {
    id: root
    property int step: 0
    property int settle: 0
    property var result: ({})

    function fail(message: string): void { console.error(`MASKED_FAIL step=${step} ${message}`); Qt.exit(1); }
    function check(ok: bool, message: string): void { if (!ok) fail(message); }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, name); if (hit) return hit; }
        return null;
    }
    function layers(item): int {
        let n = item.layer?.enabled ? 1 : 0;
        for (const kid of item.children ?? []) n += layers(kid);
        return n;
    }

    Window {
        id: win
        width: 400; height: 220; visible: true; color: "black"
        Row {
            spacing: 10
            Repeater {
                id: tiles
                model: 6
                CortetsuRoundedImage {
                    width: 100; height: 100; radius: 40
                    source: Qt.resolvedUrl(Quickshell.env("MASK_IMAGE"))
                    visible: false
                }
            }
        }
        // Its own `visible` stays true; only the ancestor is hidden.
        Item {
            id: holder; x: 150; y: 120; width: 100; height: 100; visible: false
            CortetsuRoundedImage {
                id: nested; width: 100; height: 100; radius: 10
                source: Qt.resolvedUrl(Quickshell.env("MASK_IMAGE"))
            }
        }
        CortetsuGrain { id: grain; y: 120; width: 100; height: 100; radius: 20; visible: false }
    }

    function total(): int {
        let n = layers(grain);
        for (let i = 0; i < tiles.count; i++) n += layers(tiles.itemAt(i));
        return n;
    }

    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (root.step === 0) {
                root.result.hidden = root.total();
                root.result.nestedHidden = root.layers(nested);
                root.result.looseHidden = [nested, grain, tiles.itemAt(0)].every(item => root.find(item, "effect").maskSource === null);
                holder.visible = true;
                for (let i = 0; i < tiles.count; i++) tiles.itemAt(i).visible = true;
                grain.visible = true;
                root.step = 1;
            } else if (root.step === 1 && tiles.itemAt(0).status === Image.Ready && ++root.settle > 25) {
                root.result.shown = root.total();
                root.result.nestedShown = root.layers(nested);
                const tile = tiles.itemAt(0);
                const effect = root.find(tile, "effect");
                const mask = root.find(tile, "mask");
                root.result.clip = !!effect && !!mask && effect.maskEnabled && effect.maskSource === mask
                    && effect.visible && mask.radius === 40 && effect.width === 100;
                root.result.grainClip = root.find(grain, "effect")?.maskEnabled === true && root.find(grain, "mask")?.radius === 20;
                root.step = 3;
            } else if (root.step === 3) {
                for (let i = 0; i < tiles.count; i++) tiles.itemAt(i).visible = false;
                grain.visible = false;
                root.step = 4;
            } else if (root.step === 4) {
                root.result.hiddenAgain = root.total();
                console.log("MASKED_RESULT " + JSON.stringify(root.result));
                Qt.quit();
            }
        }
    }
    Timer { interval: 20000; running: true; onTriggered: root.fail("timed out") }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-masked-") as raw:
    folder = Path(raw)
    build_tree(folder)
    (folder / "masked.qml").write_text(SHELL, encoding="utf-8")
    red = folder / "red.png"
    red.write_bytes(PNG)
    output, _ = run(folder, "masked.qml", "masked", timeout=60,
                    env={"MASK_IMAGE": str(red)})
    line = next((l for l in output.splitlines() if "MASKED_RESULT" in l), "")
    assert line, output
    result = json.loads(line.split("MASKED_RESULT", 1)[1])
    print(f"mask layers: hidden {result['hidden']}, shown {result['shown']}, hidden again {result['hiddenAgain']}")
    assert result["hidden"] == 0, f"hidden instances still hold a layer: {result}"
    assert result["hiddenAgain"] == 0, f"hiding does not release the layer: {result}"
    assert result["nestedHidden"] == 0 and result["nestedShown"] == 1, f"an ancestor's visibility is not followed: {result}"
    # An effect handed the mask while its layer was off stays blank when shown
    # (seen in the Hub's media island, whose cover arrives with the first track).
    assert result["looseHidden"], f"a hidden effect already holds its mask: {result}"
    assert result["shown"] == 7, f"shown instances lack their mask layer: {result}"
    # Offscreen the software renderer paints a MultiEffect black, so the clip is
    # checked as wiring (mask radius, maskEnabled, maskSource), not as pixels.
    assert result["clip"] and result["grainClip"], f"the rounded image lost its mask: {result}"
print("PASS: masked layers exist only while shown")
