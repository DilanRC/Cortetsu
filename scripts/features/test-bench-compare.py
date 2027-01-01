#!/usr/bin/env python3
"""The bench refuses blocks that cannot be compared, and says why (A72-12, 7.2 F00)."""
import contextlib
import copy
import importlib.util
import io
import json
import subprocess
import tempfile
from pathlib import Path

VERIFICATION = Path(__file__).resolve().parents[1] / "verification"


def module(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), VERIFICATION / f"{name}.py")
    loaded = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loaded)
    return loaded


bench, compare = module("bench-realm-shells"), module("bench-compare")
tmp = tempfile.TemporaryDirectory()
root = Path(tmp.name)


def git(*args):
    return subprocess.run(["git", "-c", "user.name=x", "-c", "user.email=x@localhost", "-C", str(root / "tree"), *args],
                          check=True, capture_output=True, text=True).stdout.strip()


# --- What a tree says about itself ------------------------------------------
tree = root / "tree"
for name, text in {"cortetsu/a.qml": "A", "docs/x.md": "x", ".gitignore": "dist/\n"}.items():
    (tree / name).parent.mkdir(parents=True, exist_ok=True)
    (tree / name).write_text(text)
git("init", "-q")
git("add", "-A")
git("commit", "-qm", "uno")
for name, text in {"runtime/shell.qml": "S", "native/helper": "H"}.items():
    (tree / "dist" / name).parent.mkdir(parents=True, exist_ok=True)
    (tree / "dist" / name).write_text(text)
(tree / "dist/runtime/BUILD.json").write_text(json.dumps({"buildId": "g1", "repositoryRevision": git("rev-parse", "HEAD")}))
clean = bench.identity(tree)
assert clean == bench.identity(tree) and clean["source"]["dirty"] == []
assert clean["build"]["revision"] == clean["source"]["sha"] and clean["build"]["generation"] == "g1"
(tree / "docs/x.md").write_text("otra cosa")
assert bench.identity(tree) == clean, "a document is not an input of the build"
(tree / "cortetsu/a.qml").write_text("B")
edited = bench.identity(tree)
assert edited["source"]["sha"] == clean["source"]["sha"], "HEAD does not see it"
assert edited["source"]["dirty"] == ["cortetsu/a.qml"] and edited["source"]["inputsDigest"] != clean["source"]["inputsDigest"]
(tree / "cortetsu/a.qml").write_text("A")
(tree / "cortetsu/nuevo.qml").write_text("N")
assert bench.identity(tree)["source"]["dirty"] == ["cortetsu/nuevo.qml"], "an untracked source is built too"
(tree / "cortetsu/nuevo.qml").unlink()
(tree / "dist/native/helper").write_text("H2")
assert bench.identity(tree)["build"]["artifactDigest"] != clean["build"]["artifactDigest"]
(tree / "dist/native/helper").write_text("H")
assert bench.identity(tree) == clean
assert bench.identity(root / "no-existe")["source"]["sha"] is None

# --- What a block must carry ------------------------------------------------
here = {"power_online": {"AC": "1"}, "platform_profile": "balanced", "governor": "powersave", "epp": "balance_power",
        "nvidia": "suspended", "load": [1, 1, 1], "time": "t"}
fixed = {"instrument": "i1", "kernel": "k", "packages": {"qt6-base": "6.12"}}


def block(values, build=clean, **more):
    return {"runs": [{"bar_ms": v, "restarts": 0, "igpu_busy_pct": None} for v in values],
            "manifest": {**copy.deepcopy(build), "measurement": {"instrumentDigest": "i1", "mode": "start", "size": "1920x1080"},
                         "environment": {"before": {**here, **fixed}, "during": [dict(here), dict(here)], "after": {**here, **fixed}},
                         "coverage": {}, **more}}


def run(action, *blocks, noise=None):
    """(exit status, what it printed, what it wrote)"""
    specs, results = [], {}
    for n, (side, data) in enumerate(blocks):
        results[f"b{n}"] = data
        specs.append(f"{side}={root / 'r.json'}#b{n}")
    (root / "r.json").write_text(json.dumps({"results": results}))
    (root / "out.json").unlink(missing_ok=True)
    if noise is not None:
        (root / "noise.json").write_text(json.dumps({"band": noise}))
    printed = io.StringIO()
    with contextlib.redirect_stdout(printed):
        status = compare.main([action, *specs, "--out", str(root / "out.json"), *(["--noise", str(root / "noise.json")] if noise is not None else [])])
    return status, printed.getvalue(), json.loads((root / "out.json").read_text())


other = copy.deepcopy(clean)
other["source"].update(sha="f" * 40, tree="t2", inputsDigest="d2")
other["build"].update(artifactDigest="a2", generation="g2", revision="f" * 40)

# A against A, clean: a band and no refusal. The absent sensor is no metric.
status, text, out = run("noise", ("a", block([100, 102, 104])), ("a", block([103, 105, 107])), ("a", block([104, 104, 104])))
assert (status, out["refused"], out["band"]) == (0, [], {"bar_ms": 3}), (status, out)

refused = {
    "source.dirty": block([1], edited),
    "build.revision": block([1], {**clean, "build": {**clean["build"], "revision": "0" * 40}}),
    "source.sha no consta": block([1], {**clean, "source": {**clean["source"], "sha": None}}),
}
halfway = block([1])
halfway["manifest"]["environment"]["during"][1]["platform_profile"] = "performance"
refused["environment.platform_profile cambió durante el bloque: \"balanced\" → \"performance\""] = halfway
unplugged = block([1])
unplugged["manifest"]["environment"]["after"]["power_online"] = {"AC": "0"}
refused["environment.power_online"] = unplugged
instrument = block([1])
instrument["manifest"]["measurement"]["instrumentDigest"] = "i2"
refused["measurement.instrumentDigest: \"i1\" → \"i2\""] = instrument
another = block([1])
for when in ("before", "after"):
    another["manifest"]["environment"][when]["platform_profile"] = "performance"
for when in another["manifest"]["environment"]["during"]:
    when["platform_profile"] = "performance"
refused["environment.platform_profile: \"balanced\" → \"performance\""] = another
refused["build.artifactDigest"] = block([1], other)
bare = block([1])
del bare["manifest"]
refused["source.tree no consta"] = bare
for field, bad in refused.items():
    status, text, out = run("noise", ("a", block([1])), ("a", bad))
    assert status == 3 and field in text and "band" not in out, (field, text)
# The build may differ between the sides, never inside one.
status, text, _ = run("compare", ("a", block([1])), ("b", block([1], other)), ("a", block([1])))
assert status == 0, text
third = copy.deepcopy(other)
third["build"]["artifactDigest"] = "a3"
status, text, _ = run("compare", ("a", block([1])), ("b", block([1], other)), ("b", block([1], third)))
assert status == 3 and "build.artifactDigest" in text and "B1 y B2" in text, text

# --- What the numbers say ---------------------------------------------------


def verdict(a1, b, a2=None, noise=0):
    blocks = [("a", block(a1)), ("b", block(b, other)), *([("a", block(a2))] if a2 else [])]
    status, _, out = run("compare", *blocks, noise={"bar_ms": noise})
    assert status == 0
    return next(row for row in out["metrics"] if row["metric"] == "bar_ms")


assert verdict([100] * 5, [80] * 5, [102] * 5)["verdict"] == "mejora"
assert verdict([100] * 5, [130] * 5, [102] * 5)["verdict"] == "empeora"
assert verdict([100] * 5, [80] * 5, [102] * 5, noise=25)["verdict"] == "sin diferencia demostrada"
assert verdict([100] * 5, [80] * 5, [150] * 5)["verdict"] == "repetir B/A/B", "the references differ as much"
assert verdict([100] * 5, [80] * 5)["verdict"] == "repetir B/A/B", "one reference is not two"
assert verdict([100] * 5, [80, 80, 80, 80, 300], [102] * 5)["verdict"] == "repetir B/A/B", "a worse tail is not an improvement"
assert verdict([0] * 3, [5] * 3, [0] * 3)["percent"] is None, "no percentage of zero"

# A start that failed and a latency nobody answered are counted, not dropped.
broken = block([1, 1])
broken["runs"].append({"error": "el shell no arrancó"})
rows = block([])
rows["runs"] = [{"name": "64 guardados", "raw_ms": [1, 2], "raw_action_ms": [5, None, 7]}]
_, text, out = run("noise", ("a", broken), ("a", block([1])))
assert out["blocks"][0]["lost"] == 1 and "A1: 1 muestras perdidas" in text
_, _, out = run("noise", ("a", rows), ("a", rows))
assert out["blocks"][0]["lost"] == 1 and set(out["band"]) == {"64 guardados · ms", "64 guardados · action_ms"}
tmp.cleanup()
print("OK: bench comparison")
