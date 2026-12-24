#!/usr/bin/env python3
"""Valida el registro canónico de integraciones 4.0 y emite sus conteos."""
import csv, sys, collections, pathlib, re
AUTH = {"AUTHORIZED", "REJECTED", "REQUIRES_AUTHORIZATION"}
STATE = {"AUTHORIZED_PENDING", "AUTHORIZED_NOT_JUSTIFIED", "ALREADY_COVERED",
         "IMPLEMENTED_UNVERIFIED",
         # Works against a simulated service, never checked with a real account.
         "SIMULATED", "VERIFIED", "BLOCKED", "NOT_APPLICABLE"}
rows = list(csv.DictReader(open(pathlib.Path(__file__).with_name("integraciones-registro.csv"))))
err = []
ids = [r["id"] for r in rows]; names = [r["candidato"].casefold() for r in rows]
if len(set(ids)) != len(ids): err.append("ids duplicados")
if len(set(names)) != len(names): err.append("candidato en dos filas (intersección)")
for r in rows:
    if r["autorizacion"] not in AUTH: err.append(f"{r['id']}: autorizacion inválida")
    if r["estado"] not in STATE: err.append(f"{r['id']}: estado inválido")
    if r["autorizacion"] == "REJECTED" and r["estado"] != "NOT_APPLICABLE":
        err.append(f"{r['id']}: rechazado con implementación")
c = collections.Counter(r["autorizacion"] for r in rows)
expect = {"AUTHORIZED": 30, "REJECTED": 45, "REQUIRES_AUTHORIZATION": 0}
for k, v in expect.items():
    if c[k] != v: err.append(f"{k}={c[k]}, se esperaba {v}")
if len(rows) != 75: err.append(f"total={len(rows)}, se esperaba 75")
by = collections.defaultdict(collections.Counter)
for r in rows: by[r["categoria"]][r["autorizacion"]] += 1
for cat, k in by.items(): print(f"{cat}: {k['AUTHORIZED']} autorizados, {k['REJECTED']} rechazados")
print("estados:", dict(collections.Counter(r["estado"] for r in rows if r["autorizacion"] == "AUTHORIZED")))
# Every INT-* cited by shipped code must be an authorized candidate (B3):
# a rejected or invented id must not reach the opt-in registry.
repo = pathlib.Path(__file__).resolve().parents[3]
auth = {r["id"] for r in rows if r["autorizacion"] == "AUTHORIZED"}
for path in list((repo / "cortetsu").rglob("*.qml")) + list((repo / "cortetsu/bin").glob("*")):
    if path.is_file():
        for cited in re.findall(r"\bINT-[A-Z0-9]+-[0-9]{2}\b", path.read_text(errors="ignore")):
            if cited not in auth: err.append(f"{path.relative_to(repo)}: {cited} no es un candidato autorizado")
for e in err: print("ERROR:", e, file=sys.stderr)
sys.exit(1 if err else 0)
