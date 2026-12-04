#!/usr/bin/env python3
"""Write scripts/features/INDEX.md: which runner executes each check.

    scripts/verification/feature-contracts-index.py           # rewrite INDEX.md
    scripts/verification/feature-contracts-index.py --check   # CI gate, writes nothing

A check is a file named test-* or eval-* under scripts/features,
scripts/verification or cortetsu/tests. It "runs" when a root reaches it,
directly or through a runner: a shell script, a *-checks.txt list, or a
crate driver under cortetsu/*/tests (parity.py, legacy_contracts.py) that
executes checks against the native binary. Roots:

- every GitHub Actions workflow (automatic when triggered by push or
  pull_request, otherwise manual);
- `cortetsu test` (the test_cmd function of scripts/cortetsu);
- scripts/verification/build-regressions.sh and nested-regressions.py.

A reference is a file name as a whole word outside comment lines, so a
check that only names another one in prose does not run it. Python checks
are leaves: they read other checks as data, they do not execute them. The
legacy oracle (developer-regressions.sh, run-legacy-oracle.py) runs its own
copies from the baseline commit and is not a root.

A check with no root must be listed in scripts/verification/archived-checks.txt
with its state. --check fails when INDEX.md is stale, a runner names a check
that does not exist, a check has neither a root nor an archive line, an
archive line names a missing or running check, or CI runs a check twice.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "scripts/features/INDEX.md"
ARCHIVE = ROOT / "scripts/verification/archived-checks.txt"
CHECK_DIRS = (ROOT / "scripts/features", ROOT / "scripts/verification", ROOT / "cortetsu/tests")
SUFFIXES = (".py", ".sh", ".mjs", ".cjs", ".js")
TOKEN = re.compile(r"(?<![\w.-])([\w.-]+\.(?:py|sh|mjs|cjs|js|txt))(?![\w.-])")
CHECKLIKE = re.compile(r"(?:test|eval)-.+|.+-checks\.txt")
STATES = {
    "manual": "se ejecuta a mano: necesita argumentos, hardware o una sesión real",
    "pendiente": "falla con el código actual; actualizarla al contrato vigente y registrarla, o borrarla",
}


def strip_comments(text: str) -> str:
    return "\n".join(line for line in text.splitlines()
                     if not line.lstrip().startswith(("#", "//")))


def checks() -> dict[str, Path]:
    found = {}
    for directory in CHECK_DIRS:
        for path in sorted(directory.iterdir()):
            if path.is_file() and path.name.startswith(("test-", "eval-")) and path.suffix in SUFFIXES:
                assert path.name not in found, f"duplicate check name: {path.name}"
                found[path.name] = path
    return found


def runners() -> dict[str, list[Path]]:
    """Files whose references are followed, by name: shell runners, check
    lists and crate drivers (several crates share parity.py)."""
    found: dict[str, list[Path]] = {}
    paths = [path for directory in (ROOT / "scripts/verification", ROOT / "scripts/features", ROOT / "cortetsu/tests")
             for path in sorted(directory.glob("*"))
             if path.suffix == ".sh" or path.name.endswith("-checks.txt")]
    paths += sorted(ROOT.glob("cortetsu/*/tests/*.py"))
    for path in paths:
        found.setdefault(path.name, []).append(path)
    return found


def workflow_roots() -> list[tuple[str, str, str]]:
    roots = []
    for path in sorted((ROOT / ".github/workflows").glob("*.yml")):
        text = path.read_text(encoding="utf-8")
        name = re.search(r"^name:\s*(.+)$", text, re.MULTILINE).group(1).strip().strip("'\"")
        triggers = re.search(r"^on:\s*\n((?:[ \t]+.*\n|\s*\n)*)", text, re.MULTILINE)
        block = triggers.group(1) if triggers else ""
        kind = "ci" if re.search(r"^\s+(push|pull_request):", block, re.MULTILINE) else "ci-manual"
        if kind == "ci" and re.search(r"^\s+paths:", block, re.MULTILINE):
            kind = "ci-manual"  # runs only when its own file changes
        roots.append((f"CI: {name}", kind, strip_comments(text)))
    return roots


def local_roots() -> list[tuple[str, str, str]]:
    cli = (ROOT / "scripts/cortetsu").read_text(encoding="utf-8")
    body = re.search(r"^test_cmd\(\) \{\n(.*?)^\}", cli, re.MULTILINE | re.DOTALL).group(1)
    body = body.replace("developer-regressions.sh", "")  # legacy oracle, not a root
    roots = [("cortetsu test", "local", strip_comments(body))]
    for name in ("build-regressions.sh", "nested-regressions.py"):
        roots.append((name, "local", strip_comments((ROOT / "scripts/verification" / name).read_text(encoding="utf-8"))))
    return roots


def reach(text: str, nodes: dict[str, Path], follow: dict[str, list[Path]]) -> list[str]:
    """Every check reference reachable from text, one entry per reference
    site. A check-like name that is neither a check nor a runner is kept so
    that it is reported as missing."""
    hits, seen, queue = [], set(), [text]
    while queue:
        for name in TOKEN.findall(queue.pop()):
            if name in nodes or (name not in follow and CHECKLIKE.fullmatch(name)):
                hits.append(name)
            if name in follow and name not in seen:
                seen.add(name)
                queue += [strip_comments(path.read_text(encoding="utf-8", errors="replace")) for path in follow[name]]
    return hits


def archive() -> dict[str, tuple[str, str]]:
    entries = {}
    for number, line in enumerate(ARCHIVE.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        match = re.fullmatch(r"(\S+)\s+(manual|pendiente):\s*(.+)", line.strip())
        assert match, f"{ARCHIVE.name}:{number}: expected '<check> <state>: <reason>'"
        entries[match.group(1)] = (match.group(2), match.group(3))
    return entries


def analyse():
    nodes, follow = checks(), runners()
    by_check: dict[str, list[tuple[str, str]]] = {}
    ci_sites: dict[str, int] = {}
    missing = set()
    for label, kind, text in workflow_roots() + local_roots():
        for name in reach(text, nodes, follow):
            if name not in nodes:
                if name not in follow:
                    missing.add(f"{label}: {name}")
                continue
            if (label, kind) not in by_check.setdefault(name, []):
                by_check[name].append((label, kind))
            if kind == "ci":
                ci_sites[name] = ci_sites.get(name, 0) + 1
    return nodes, by_check, ci_sites, missing, archive()


def cell(text: str) -> str:
    return text.replace("|", "\\|")


def display(path: Path) -> str:
    return path.relative_to(ROOT).as_posix().removeprefix("scripts/features/")


def render(nodes, by_check, archived) -> str:
    automatic = sorted(n for n in by_check if any(kind == "ci" for _, kind in by_check[n]))
    local = sorted(n for n in by_check if n not in automatic)
    rows = lambda names: [f"| `{display(nodes[n])}` | {'; '.join(label for label, _ in by_check[n])} |" for n in names]
    lines = [
        "# Registro de comprobaciones",
        "",
        "Generado por `scripts/verification/feature-contracts-index.py`; no editar a mano.",
        "CI comprueba que está al día (`--check`, workflow «Cortetsu static validation»).",
        "",
        f"- **{len(automatic)}** se ejecutan en CI en cada push y pull request.",
        f"- **{len(local)}** solo se ejecutan en suites locales o en workflows manuales.",
        f"- **{len(archived)}** no tienen ejecución y están archivadas con su estado en",
        "  [`archived-checks.txt`](../verification/archived-checks.txt).",
        "",
        "Una comprobación nueva se registra en una suite o, con motivo, en el archivo de",
        "archivadas; si no, `--check` falla. Cómo se ejecuta cada suite:",
        "[docs/TESTING.md](../../docs/TESTING.md).",
        "",
        "## En CI",
        "",
        "| Comprobación | Dónde se ejecuta |",
        "| --- | --- |",
        *rows(automatic),
        "",
        "## Solo en suites locales o manuales",
        "",
        "| Comprobación | Dónde se ejecuta |",
        "| --- | --- |",
        *rows(local),
        "",
        "## Archivadas",
        "",
        *[f"- **{state}**: {STATES[state]}." for state in STATES],
        "",
        "| Comprobación | Estado | Motivo |",
        "| --- | --- | --- |",
        *[f"| `{display(nodes[n])}` | {archived[n][0]} | {cell(archived[n][1])} |" for n in sorted(archived) if n in nodes],
    ]
    return "\n".join(lines) + "\n"


def main() -> int:
    nodes, by_check, ci_sites, missing, archived = analyse()
    errors = [f"un runner nombra una comprobación inexistente: {m}" for m in sorted(missing)]
    errors += [f"sin suite ni línea en archived-checks.txt: {display(nodes[n])}"
               for n in sorted(nodes) if n not in by_check and n not in archived]
    errors += [f"archived-checks.txt nombra una comprobación inexistente: {n}" for n in sorted(archived) if n not in nodes]
    errors += [f"archivada pero con suite (quitar de archived-checks.txt): {n}" for n in sorted(archived) if n in by_check]
    errors += [f"CI la ejecuta {count} veces: {n}" for n, count in sorted(ci_sites.items()) if count > 1]
    text = render(nodes, by_check, archived)
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            errors.append("scripts/features/INDEX.md no está al día: ejecutar scripts/verification/feature-contracts-index.py")
    elif not errors:
        OUT.write_text(text, encoding="utf-8")
    for error in errors:
        print(f"FAIL: {error}", file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
