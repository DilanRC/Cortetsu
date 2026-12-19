#!/usr/bin/env python3
"""Evaluate the display transaction command boundary.

The transaction moved from the bash/Python helper to the native hardware
runtime: cortetsu/bin/cortetsu-display-transaction only execs it now.
"""

from pathlib import Path


root = Path(__file__).resolve().parents[2]
runtime = root / "cortetsu/hardware-runtime-rs/src"
display = (runtime / "display.rs").read_text(encoding="utf-8")
util = (runtime / "util.rs").read_text(encoding="utf-8")
entry = (root / "cortetsu/bin/cortetsu-display-transaction").read_text(encoding="utf-8")
checks = {
    "entry point delegates to the native owner": 'cortetsu-hardware-runtime" cortetsu-display-transaction' in entry,
    "Lua eval translation": "fn lua_command(command: &Value) -> Result<String>" in display,
    "safe monitor API": 'hypr(&["eval", lua], timeout)' in util and "hypr_eval(&batch, 6.)?;" in display,
    "disable path": "disabled = true" in display and "disabled = false" in display,
    "rollback uses executor": "let p = checked_plan(original)" in display and "execute(&p)?;" in display,
}
missing = [name for name, passed in checks.items() if not passed]
if missing:
    raise SystemExit("FAIL: " + ", ".join(missing))
print(f"PASS: display transaction Lua boundary {len(checks)}/{len(checks)}")
