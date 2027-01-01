#!/usr/bin/env python3
"""Decide what blocks of bench-realm-shells.py prove, or why they prove nothing.

  bench-compare.py noise a=FILE#LABEL a=FILE#LABEL ... [--out noise.json]
  bench-compare.py compare a=FILE#LABEL b=FILE#LABEL a=FILE#LABEL [--noise noise.json] [--out FILE]

`a` is the reference and `b` the candidate, in the order they were measured.
Without #LABEL a file must hold a single block. Lower is better for every metric.

A block is refused, naming the field and both values, when its identity is
missing, when it was not built from a clean commit, or when the power profile,
the supply or another condition changed while it was measured. Two blocks are
refused when the instrument, the packages, the size or the conditions differ.
The source and the build may differ between `a` and `b`, never within a side.

noise    the band of each metric: the largest difference between the medians of
         consecutive pairs of the same build. It is set before looking at `b`.
compare  the median of `b` against the mean of the medians of `a`, and the p95
         apart. A difference inside the band is not one. References as far apart
         as the effect, or a median and a p95 that disagree, ask for another
         round, B/A/B.

Ends with 0 when everything could be compared, 3 when something was refused.
"""
import argparse
import json
import math
import statistics
import sys
from pathlib import Path

CONDITIONS = ("power_online", "platform_profile", "governor", "epp")
FIXED = ("instrument", "kernel", "packages")
IDENTITY = (("source", "sha"), ("source", "tree"), ("source", "dirty"), ("source", "inputsDigest"),
            ("build", "artifactDigest"), ("build", "generation"), ("build", "revision"), ("measurement", "instrumentDigest"))
# Numbers of a run that describe it and are not something to improve.
NOT_METRICS = {"restarts", "igpu_read", "igpu_absent", "dgpu_read", "dgpu_absent", "procs", "n"}
SURE = ("mejora", "empeora")


def p95(values):
    """Nearest rank: the 29th of 30."""
    return sorted(values)[math.ceil(0.95 * len(values)) - 1]


def said(value):
    """Short, and without the paths or names of whoever measured."""
    text = json.dumps(value, ensure_ascii=False, sort_keys=True)
    return text if len(text) <= 90 else text[:87] + "..."


def refusals(name, block):
    """Why one block certifies nothing by itself."""
    manifest = block.get("manifest") or {}
    out = [f"{name}: {group}.{key} no consta" for group, key in IDENTITY
           if (manifest.get(group) or {}).get(key) is None]
    if out:
        return out
    source, build = manifest["source"], manifest["build"]
    if source["dirty"]:
        out.append(f"{name}: source.dirty: [] → {said(source['dirty'])}")
    if build["revision"] != source["sha"]:
        out.append(f"{name}: build.revision: {source['sha'][:12]} → {build['revision'][:12]}")
    environment = manifest.get("environment") or {}
    before = environment.get("before")
    if not before or not environment.get("after"):
        return [*out, f"{name}: environment no consta"]
    for key in (*CONDITIONS, *FIXED):
        # Absent at the start and absent later is a machine without that sensor.
        for later in (*environment.get("during", []), environment["after"]):
            if key in later and later[key] != before.get(key):
                out.append(f"{name}: environment.{key} cambió durante el bloque: {said(before.get(key))} → {said(later[key])}")
                break
    return out


def mismatches(one, other, same_build):
    """Why two blocks cannot be held against each other. Each is (name, block)."""
    (a, first), (b, second) = one, other
    x, y = first["manifest"], second["manifest"]
    pairs = [(f"measurement.{key}", x["measurement"].get(key), y["measurement"].get(key))
             for key in sorted({*x["measurement"], *y["measurement"]})]
    pairs += [(f"environment.{key}", x["environment"]["before"].get(key), y["environment"]["before"].get(key))
              for key in (*CONDITIONS, *FIXED)]
    if same_build:
        pairs += [(f"{group}.{key}", x[group].get(key), y[group].get(key))
                  for group, key in (("source", "inputsDigest"), ("build", "artifactDigest"))]
    return [f"{a} y {b}: {field}: {said(left)} → {said(right)}" for field, left, right in pairs if left != right]


def samples(block):
    """{metric: values}. A run that failed has none, and is counted apart."""
    out = {}
    for run in block["runs"]:
        if "name" in run:  # notify and cli: one row per population or command
            for key, values in run.items():
                if key.startswith("raw_"):
                    out[f"{run['name']} · {key[4:]}"] = [v for v in values if v is not None]
            continue
        for key, value in run.items():
            if isinstance(value, (int, float)) and not isinstance(value, bool) and key not in NOT_METRICS:
                out.setdefault(key, []).append(value)
    return {key: values for key, values in out.items() if values}


def lost(block):
    return sum("error" in run for run in block["runs"]) + sum(
        sum(v is None for v in values) for run in block["runs"] for key, values in run.items() if key.startswith("raw_"))


def medians(blocks, metric):
    return [statistics.median(s[metric]) for s in blocks if metric in s]


def noise(blocks):
    """The band of each metric, from consecutive blocks of one build."""
    bands = {}
    for left, right in zip(blocks, blocks[1:]):
        for metric in left.keys() & right.keys():
            gap = abs(statistics.median(left[metric]) - statistics.median(right[metric]))
            bands[metric] = max(bands.get(metric, 0), gap)
    return bands


def decide(metric, a, b, band):
    """What the blocks of `a` and of `b` say about one metric."""
    at, bt = medians(a, metric), medians(b, metric)
    if not at or not bt:
        return {"metric": metric, "verdict": "sin medida", "why": "falta en " + ("la referencia" if not at else "la candidata")}
    base, now = statistics.mean(at), statistics.mean(bt)
    tail_a = statistics.mean(p95(s[metric]) for s in a if metric in s)
    tail_b = statistics.mean(p95(s[metric]) for s in b if metric in s)
    spread = max(at) - min(at)
    change, tail = now - base, tail_b - tail_a
    if abs(change) <= (band or 0):
        verdict, why = "sin diferencia demostrada", "cabe en el ruido"
    elif abs(change) <= spread:
        verdict, why = "repetir B/A/B", "las referencias se separan tanto como el efecto"
    elif change * tail < 0 and abs(tail) > max(band or 0, spread):
        verdict, why = "repetir B/A/B", "la mediana y el p95 se contradicen"
    elif len(at) < 2:
        verdict, why = "repetir B/A/B", "falta la segunda referencia"
    else:
        verdict, why = SURE[change > 0], ""
    return {"metric": metric, "verdict": verdict, "why": why, "a": [round(v, 2) for v in at], "b": [round(v, 2) for v in bt],
            "n": [sum(len(s.get(metric, [])) for s in side) for side in (a, b)], "change": round(change, 2),
            "percent": round(100 * change / base, 1) if base else None, "p95": [round(tail_a, 2), round(tail_b, 2)],
            "band": None if band is None else round(band, 2), "spread": round(spread, 2)}


def load(spec):
    side, _, place = spec.partition("=")
    if side not in ("a", "b") or not place:
        raise SystemExit(f"«{spec}» no es a=ARCHIVO#ETIQUETA ni b=ARCHIVO#ETIQUETA")
    path, _, label = place.partition("#")
    results = json.loads(Path(path).read_text())["results"]
    if not label:
        if len(results) != 1:
            raise SystemExit(f"{path} trae {len(results)} bloques: di cuál con #ETIQUETA ({', '.join(results)})")
        label = next(iter(results))
    if label not in results:
        raise SystemExit(f"{path} no trae «{label}»: {', '.join(results)}")
    return side, results[label]


def check(blocks):
    """Every reason to refuse the series. `blocks` is [(name, side, block)]."""
    out = [why for name, _, block in blocks for why in refusals(name, block)]
    if out:
        return out
    for at, (name, side, block) in enumerate(blocks[1:], 1):
        out += mismatches((blocks[0][0], blocks[0][2]), (name, block), side == blocks[0][1])
        # The first block stands for its side only; the other side has its own.
        earlier = next(((n, b) for n, s, b in blocks[:at] if s == side), None)
        if side != blocks[0][1] and earlier:
            out += [why for why in mismatches(earlier, (name, block), True) if why not in out]
    return out


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", choices=["noise", "compare"])
    parser.add_argument("blocks", nargs="+", metavar="a|b=FILE#LABEL")
    parser.add_argument("--noise", help="what `noise` wrote")
    parser.add_argument("--out")
    args = parser.parse_args(argv)
    loaded, count = [], {"a": 0, "b": 0}
    for spec in args.blocks:
        side, block = load(spec)
        count[side] += 1
        loaded.append((f"{side.upper()}{count[side]}", side, block))
    if args.action == "noise" and (count["b"] or count["a"] < 2) or args.action == "compare" and not (count["a"] and count["b"]):
        raise SystemExit("el ruido pide dos o más bloques «a»; comparar pide «a» y «b»")
    refused = check(loaded)
    for why in refused:
        print("NO COMPARABLE ·", why)
    out = {"refused": refused, "blocks": [{"name": name, "source": (b.get("manifest") or {}).get("source"),
                                         "coverage": (b.get("manifest") or {}).get("coverage"), "lost": lost(b)} for name, _, b in loaded]}
    if not refused:
        side = {s: [samples(b) for _, where, b in loaded if where == s] for s in "ab"}
        if args.action == "noise":
            out["band"] = noise(side["a"])
            for metric, band in sorted(out["band"].items()):
                print(f"{metric:<34} ± {band:.2f}")
        else:
            bands = json.loads(Path(args.noise).read_text())["band"] if args.noise else {}
            metrics = sorted({m for s in (*side["a"], *side["b"]) for m in s})
            out["metrics"] = [decide(m, side["a"], side["b"], bands.get(m)) for m in metrics]
            for row in out["metrics"]:
                if "a" not in row:
                    print(f"{row['metric']:<34} {row['verdict']}: {row['why']}")
                    continue
                percent = "" if row["percent"] is None else f" ({row['percent']:+.1f} %)"
                print(f"{row['metric']:<34} A {row['a']} B {row['b']}  {row['change']:+.2f}{percent}  p95 {row['p95']}  "
                      f"n {row['n']}  {row['verdict']}{': ' + row['why'] if row['why'] else ''}")
        for block in out["blocks"]:
            if block["lost"]:
                print(f"{block['name']}: {block['lost']} muestras perdidas, contadas aparte")
    if args.out:
        Path(args.out).write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
    return 3 if refused else 0


if __name__ == "__main__":
    sys.exit(main())
