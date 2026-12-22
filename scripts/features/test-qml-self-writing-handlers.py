#!/usr/bin/env python3
"""No `on<Property>Changed` handler writes the property it watches.

Such a handler depends on the value reading back as written. Qt 6.12.1 can lose
the property storage of a live object (QTBUG-152364): the read keeps giving the
old value and the handler calls itself until the stack ends. Functions of the
same file called from the handler count too. A write to another object
(`panel.hovered = hovered`) does not, nor do native properties (the `running`
of a Process), which do not live in that storage.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
# Writes that end the chain by themselves, with the reason.
ALLOWED = {
    # Only ever clears it, and the handler does nothing else once it is false.
    ("modules/wallpaper/SteamLibrary.qml", "animatePreview"),
    # Resets it to -1, and any value up to 0 (a lost one reads 0) returns first.
    ("modules/hardware/ProcessesPage.qml", "wantedPid"),
}
KEYWORDS = {"if", "for", "while", "switch", "return", "function", "catch"}


def statement(text: str, start: int) -> str:
    end = text.find("\n", start)
    end = len(text) if end < 0 else end
    if "{" not in text[start:end]:
        return text[start:end]
    depth, at = 0, text.index("{", start)
    for index in range(at, len(text)):
        depth += (text[index] == "{") - (text[index] == "}")
        if depth == 0:
            return text[start:index + 1]
    return text[start:]


def owner(text: str, at: int) -> str:
    """The own lines, without nested blocks, of the QML object that holds `at`."""
    depth = 0
    for index in range(at - 1, -1, -1):
        depth += (text[index] == "}") - (text[index] == "{")
        if depth < 0:
            break
    own, depth = [], 0
    for char in statement(text, index):
        depth += (char == "{") - (char == "}")
        if depth == 1:
            own.append(char)
    return "".join(own)


def findings(text: str) -> list[tuple[str, int]]:
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m[0].count("\n"), text, flags=re.S)
    text = re.sub(r"(?<!:)//[^\n]*", "", text)
    functions = {m[1]: statement(text, m.start()) for m in re.finditer(r"\bfunction\s+(\w+)\s*\(", text)}

    def reach(body: str, seen: frozenset) -> str:
        found = body
        for name in set(re.findall(r"(?<![\w.])(?:root\.)?(\w+)\s*\(", body)) - KEYWORDS - seen:
            if name in functions:
                found += "\n" + reach(functions[name], seen | {name})
        return found

    result = []
    for match in re.finditer(r"^[ \t]*on([A-Z]\w*)Changed\s*:[ \t]*", text, re.M):
        name = match[1][0].lower() + match[1][1:]
        # `other.x = x` writes another object unless `other` is this one's id.
        own = owner(text, match.start())
        if not re.search(rf"\bproperty\s[^\n:;]*\b{name}\b", own):
            continue
        ident = re.search(r"\bid\s*:\s*(\w+)", own)
        targets = [r"(?<![\w.])"] + ([rf"(?<![\w.]){ident[1]}\."] if ident else [])
        body = reach(statement(text, match.end()), frozenset())
        write = rf"{name}\s*(?:=(?![=>])|\+=|-=|\+\+|--)"
        if any(re.search(target + write, body) for target in targets) \
                and not re.search(rf"\b(?:const|let|var)\s+{name}\b", body):
            result.append((name, text[:match.start()].count("\n") + 1))
    return result


def self_test() -> None:
    loop = "Item {\n id: root\n property bool a\n onAChanged: {\n  if (!a)\n   a = true;\n }\n}\n"
    assert findings(loop) == [("a", 4)]
    assert findings(loop.replace("   a = true", "   root.a = true")) == [("a", 4)]
    assert findings("Item {\n id: root\n property int a; function f() { a = 1; }\n onAChanged: f()\n}\n") == [("a", 4)]
    assert not findings("Item {\n id: root\n HoverHandler {\n  onHoveredChanged: root.hovered = hovered\n }\n}\n")
    assert not findings("Item {\n onAChanged: b = a === 1\n}\n")


self_test()
bad = []
for path in sorted(ROOT.rglob("*.qml")):
    relative = path.relative_to(ROOT).as_posix()
    if relative.startswith("tests/") or "/target/" in relative:
        continue
    bad += [f"{relative}:{line}: on{name[0].upper()}{name[1:]}Changed writes `{name}`"
            for name, line in findings(path.read_text(encoding="utf-8")) if (relative, name) not in ALLOWED]
if bad:
    sys.exit("FAIL: a handler rewrites the property it watches\n" + "\n".join(bad))
print("PASS: no property handler rewrites the property it watches")
