#!/usr/bin/env python3
"""The bench tells «nothing was read» from zero, and p95 is a rank (N6, F00)."""
import importlib.util
from pathlib import Path

path = Path(__file__).resolve().parents[1] / "verification/bench-realm-shells.py"
spec = importlib.util.spec_from_file_location("bench", path)
bench = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bench)

assert bench.observed([None, None]) == {"mean": None, "read": 0, "absent": 2}, "an absent GPU is not an idle one"
assert bench.observed([0, None, 10]) == {"mean": 5, "read": 2, "absent": 1}
assert bench.observed([0, 0])["mean"] == 0, "a real zero stays"
assert bench.p95(list(range(1, 31))) == 29
assert bench.p95([3, 1, 2]) == 3
assert bench.p95([7]) == 7
runs = [{"a": None, "b": 1}, {"a": 4, "b": 3, "c": 2}]
assert bench.summary(runs)["a"]["n"] == 1, "a missing reading does not count as a sample"
assert set(bench.summary(runs)) == {"a", "b", "c"}
assert "a" not in bench.summary([{"a": None}])
print("OK: bench instrument")
