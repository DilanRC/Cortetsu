#!/usr/bin/env python3
"""Documentation gate: links, cited paths and generated documents.

    scripts/verification/check-docs.py            # all checks, exit 1 on any finding
    scripts/verification/check-docs.py --report   # findings per document, exit 0

Checks every tracked Markdown file outside docs/history/ and the evidence
folders (archived reports keep the links of their time):

1. A relative Markdown link points at a file or folder that exists, and its
   #anchor, when it targets a Markdown file, at one of its headings.
2. A repository source path in backticks (`cortetsu/...`, `scripts/...`,
   `docs/...` and the other top-level folders; a folder ending in / or a file
   with a source or document extension) exists, from the repository root,
   cortetsu/ or a folder of the document. Placeholders (<x>, *, {a,b}, ...)
   and runtime files such as cortetsu/preferences.json are skipped.
3. Generated documents match their generator (each generator's --check).

Archived documents (docs/history/**) are only checked for links into the
current documentation, so that moving a document cannot strand them.
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOP = ("cortetsu/", "scripts/", "docs/", "dotfiles/", "config/", "profiles/", "packages/",
       "core/", "agent-realms/", "tests/", ".github/", "dist/")
EXEMPT = ("docs/history/", "docs/migration/F", "docs/migration/stabilization/evidence/", "docs/evidence/")
SOURCE = {".qml", ".js", ".mjs", ".cjs", ".py", ".rs", ".go", ".sh", ".md", ".yml", ".toml", ".lua", ".txt"}
GENERATED = [
    ["scripts/verification/feature-contracts-index.py", "--check"],
    ["scripts/verification/ipc-inventory.py", "--check"],
    ["scripts/verification/qml-inventory.py", "--check", "docs/architecture/qml-inventory.md"],
    ["scripts/verification/work-census.py", "--check", "docs/architecture/work-census.md"],
    ["docs/roadmap/4.0-borrador/estado-fases.py", "--check"],
    ["docs/roadmap/4.0-borrador/integraciones-check.py"],
]
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)|!\[[^\]]*\]\(([^)\s]+)\)")
CODE = re.compile(r"`([^`\n]+)`")
FENCE = re.compile(r"^(```|~~~).*?^\1", re.MULTILINE | re.DOTALL)


def tracked_markdown() -> list[Path]:
    names = subprocess.run(["git", "ls-files", "-z", "*.md"], cwd=ROOT, capture_output=True, check=True).stdout
    return [ROOT / name for name in names.decode().split("\0") if name and (ROOT / name).is_file()]


def slug(heading: str) -> str:
    """GitHub heading anchor."""
    text = re.sub(r"<[^>]+>|`", "", heading.strip().lower())
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    return re.sub(r"[^\w\- ]", "", text).replace(" ", "-")


def anchors(path: Path) -> set[str]:
    seen: dict[str, int] = {}
    found = set()
    for line in FENCE.sub("", path.read_text(encoding="utf-8", errors="replace")).splitlines():
        match = re.match(r"#{1,6}\s+(.*?)\s*#*\s*$", line)
        if match:
            base = slug(match.group(1))
            count = seen.get(base, 0)
            seen[base] = count + 1
            found.add(base if count == 0 else f"{base}-{count}")
    return found


def check_file(path: Path, archived: bool) -> list[str]:
    findings = []
    text = path.read_text(encoding="utf-8", errors="replace")
    prose = FENCE.sub("", text)
    for match in LINK.finditer(prose):
        target = match.group(1) or match.group(2)
        if re.match(r"^[a-z][a-z0-9+.-]*:", target) or target.startswith("#") and archived:
            continue
        file_part, _, anchor = target.partition("#")
        resolved = (path.parent / file_part).resolve() if file_part else path
        if archived and ROOT / "docs/history" in resolved.parents:
            continue
        if archived and not str(resolved).startswith(str(ROOT / "docs")):
            continue
        if not resolved.exists():
            findings.append(f"enlace roto: {target}")
        elif anchor and resolved.suffix == ".md" and anchor not in anchors(resolved):
            findings.append(f"ancla inexistente: {target}")
    if archived:
        return findings
    for match in CODE.finditer(prose):
        token = match.group(1).strip().rstrip(".,:;)")
        if not token.startswith(TOP) or re.search(r"[<>*{}$|]|\.\.\.|…|\s", token):
            continue
        token = token.split("#")[0].split(":")[0]
        if not token.endswith("/") and Path(token).suffix not in SOURCE:
            continue  # runtime files (~/.config/cortetsu/x.json) share these prefixes
        bases = [ROOT, ROOT / "cortetsu", *[d for d in path.parents if ROOT in d.parents]]
        if not any((base / token).exists() for base in bases):
            findings.append(f"ruta citada inexistente: {token}")
    return findings


def main() -> int:
    report = "--report" in sys.argv
    total = 0
    for path in sorted(tracked_markdown()):
        relative = path.relative_to(ROOT).as_posix()
        findings = check_file(path, relative.startswith(EXEMPT))
        for finding in sorted(set(findings)):
            print(f"{relative}: {finding}")
        total += len(set(findings))
    for command in GENERATED:
        result = subprocess.run([sys.executable, *command], cwd=ROOT, capture_output=True, text=True)
        if result.returncode:
            print(f"documento generado desfasado: {' '.join(command)}")
            total += 1
    print(f"{total} hallazgo(s)", file=sys.stderr)
    return 0 if report or total == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
