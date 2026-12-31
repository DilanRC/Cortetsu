#!/usr/bin/env python3
"""What the Center says it has seen working is what the register says."""
import csv
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
nav = (ROOT / "cortetsu/modules/center/CenterNav.js").read_text()
sections = {name: re.findall(r"INT-[A-Z]+-\d+", ids) for name, ids in re.findall(r'\{ id: "(\w+)".*?ids: \[(.*?)\]', nav)}
block = nav[nav.index("const proofs"):nav.index("function simulated")]
proofs = {name: (read == "true", simulated == "true")
          for name, read, simulated in re.findall(r"(\w+): \{ read: (\w+), simulated: (\w+) \}", block)}
with (ROOT / "docs/roadmap/4.0-borrador/integraciones-registro.csv").open(newline="") as file:
    rows = {row[0]: row for row in csv.reader(file)}

assert set(proofs) <= set(sections), set(proofs) - set(sections)
for name, ids in sections.items():
    if not ids:
        continue
    row = rows[ids[0]]
    assert row[3] == "AUTHORIZED" and row[4] != "AUTHORIZED_NOT_JUSTIFIED", f"{name}: {ids[0]} is not in the scope"
    # Only the note of the Center's own session speaks of what it does.
    note = row[-1].partition("Centro de Integraciones, 2026-12-24:")[2]
    simulated = row[4] == "SIMULATED" or bool(re.search(r"simulad|simulacro|contra un doble", note))
    assert proofs.get(name, (False, False))[1] == simulated, f"{name}: {note or 'no note'}"
    if proofs.get(name, (False,))[0]:
        assert re.search(r"real", note), f"{name}: {note}"
print("center proof: PASS")
