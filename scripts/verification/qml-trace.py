#!/usr/bin/env python3
"""Where a start goes: own time of every QML file in a qmlprofiler trace.

Optional and from outside: the shell has no code to measure itself. In a realm
or a nested session, never on the desktop in use:

  qs --debug 3768 --waitfordebug -p dist/runtime/shell.qml &
  qmlprofiler -a 127.0.0.1 -p 3768 --include javascript,compiling,creating,binding,handlingsignal -o start.qtd
  qml-trace.py start.qtd [MILLISECONDS]     only what began before then

Own time leaves out what runs inside: a file is not charged for its children.
The profiler makes everything slower, and the first start of a HOME also pays
for the font cache: compare shares, not milliseconds, and never with a start
that had no profiler.
"""
import collections
import sys
import xml.etree.ElementTree as ET


def own_times(path, limit_ms=float("inf")):
    root = ET.parse(path).getroot()
    events = {}
    for event in root.find("eventData"):
        text = lambda tag: event.findtext(tag) or ""
        name = text("filename").split("/runtime/")[-1].split("/current/")[-1]
        events[event.get("index")] = (text("type"), name, text("line"), (text("details") or text("displayname")).replace("\n", " ")[:80])
    spans = sorted((int(x.get("startTime")), -int(x.get("duration") or 0), x.get("eventIndex")) for x in root.find("profilerDataModel"))
    own, calls, inside = collections.Counter(), collections.Counter(), []
    for start, minus, index in spans:
        if not minus or start - spans[0][0] > limit_ms * 1e6:
            continue
        while inside and inside[-1][0] <= start:
            inside.pop()
        if inside:
            own[inside[-1][1]] += minus
        own[index] -= minus
        calls[index] += 1
        inside.append((start - minus, index))
    return events, own, calls


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    events, own, calls = own_times(sys.argv[1], *map(float, sys.argv[2:3]))
    for title, key, rows in (("Por clase", lambda e: e[:1], 9), ("Por archivo", lambda e: e[:2], 30), ("Por sitio", lambda e: e, 30)):
        time, count = collections.Counter(), collections.Counter()
        for index, value in own.items():
            time[key(events[index])] += value
            count[key(events[index])] += calls[index]
        print(f"\n{title}")
        for where, value in time.most_common(rows):
            print(f"{value / 1e6:9.1f} ms {count[where]:6}  {' · '.join(x for x in where if x)}")


if __name__ == "__main__":
    main()
