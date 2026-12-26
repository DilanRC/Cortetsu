#!/usr/bin/env python3
"""Draws one small icon font per theme from the skeletons in icon_skeletons.py.

  build-icon-fonts.py            writes cortetsu/assets/icons/*.ttf and theme/IconGlyphs.js
  build-icon-fonts.py --check    the committed files come from these sources
  build-icon-fonts.py --only ink --out DIR   one theme, somewhere else

Every theme has the same drawing and another hand: a brush, scissors, a steel
edge, a line of stitches. The hand is geometry, so each stroke is a distance
field: joining two is a maximum, cutting one out of the other a minimum, and
the outline is where the field crosses zero.

Needs numpy and fontTools, only here: the shell loads the fonts as they are.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
OUT = REPO / "cortetsu/assets/icons"
TABLE = REPO / "cortetsu/theme/IconGlyphs.js"
sys.path.insert(0, str(HERE))
from icon_skeletons import ALIASES, GLYPHS  # noqa: E402

UNITS = 600           # units per em: 25 for each unit of the 24 grid
# Material Symbols' line, so that an icon with a drawing and one without it
# take the same room.
ASCENT, DESCENT = round(UNITS * 1.1), round(UNITS * .1)
STEP = 0.125          # field sample, in grid units
LOW, HIGH = -1.0, 25.0
TOLERANCE = 0.04      # how far a simplified outline may leave the traced one

# half: half the stroke. ends: what closes an open stroke. The rest is what
# makes the hand; see `reach` and `finish`.
HANDS = {
    "ink": {"half": .95, "ends": "round", "taper": (1.3, .5)},                  # brush: loaded, then dry
    "washi": {"half": .95, "ends": "butt", "facet": 1.5},                       # paper cut with scissors
    "kurogane": {"half": .95, "ends": "blade", "facet": 5},                     # steel plate: eight sides, ends on the slant
    "urushi": {"half": .62, "ends": "round", "bead": 1.25},                     # gold line and drop on lacquer
    "aizome": {"half": .85, "ends": "round", "stitch": (2.7, 2.15)},            # sashiko stitches
    "raku": {"half": 1.3, "ends": "round", "crack": .3},                        # fired clay, mended
    "koke": {"half": .72, "ends": "round", "sprout": 1.5},                      # a stem that starts in a bud
    "fuji": {"half": .95, "ends": "round", "leaf": (.38, 1.2)},                 # thin, full, thin
    "yoru": {"half": .95, "ends": "round", "moon": .55},                        # lit from one side
    "shinkai": {"half": .62, "ends": "round", "bubble": (1.5, .72), "ripple": (.4, 3)},  # rings of water, ends in air bubbles
    "matcha": {"half": .95, "ends": "round", "flat": (1.15, .6)},               # flat brush, thick across
    "sakura": {"half": .68, "ends": "round", "petal": 1.55, "ripple": (.5, 5)},  # five petals round a ring, one at each end
    "yozakura": {"half": .95, "ends": "round", "moon": .3, "adrift": (1.3, .8)},  # lit by a lantern; the line lets go of a petal
    "seiji": {"half": 1.0, "ends": "round", "open": (.1, 3.4)},                 # a ring the glaze leaves open
    "yuki": {"half": .55, "ends": "butt", "crystal": 1.5},                      # needles of ice
    "shirokuro": {"half": .95, "ends": "butt", "flat": (.6, 1.4)},              # high contrast, thick down
}


def flatten(path: str, facet: float) -> list[tuple[list[tuple[float, float]], bool]]:
    """Subpaths as points, and whether each one closes."""
    from fontTools.pens.recordingPen import RecordingPen
    from fontTools.svgLib.path import parse_path

    pen = RecordingPen()
    parse_path(path, pen)
    curves: list[tuple[list, bool]] = []
    points: list = []
    # Scissors turn a curve into a few straight cuts.
    length = facet if facet else .45
    for verb, args in pen.value:
        if verb == "moveTo":
            points = [args[0]]
        elif verb == "lineTo":
            points.append(args[0])
        elif verb in ("curveTo", "qCurveTo"):
            hull = [points[-1], *args]
            size = sum(math.dist(a, b) for a, b in zip(hull, hull[1:]))
            steps = max(2, round(size / length))
            for i in range(1, steps + 1):
                t, layer = i / steps, hull
                while len(layer) > 1:
                    layer = [((1 - t) * a[0] + t * b[0], (1 - t) * a[1] + t * b[1]) for a, b in zip(layer, layer[1:])]
                points.append(layer[0])
        if verb in ("closePath", "endPath"):
            clean = [points[0]]
            for p in points[1:]:
                if math.dist(p, clean[-1]) > 1e-3:
                    clean.append(p)
            closed = verb == "closePath"
            if closed and len(clean) > 1 and math.dist(clean[0], clean[-1]) < 1e-3:
                clean.pop()
            curves.append((clean, closed))
    return curves


def opened(ring, where: float, gap: float):
    """A closed ring as an open line, without `gap` units from `where` (0 to 1)."""
    lengths = [math.dist(a, b) for a, b in zip(ring, ring[1:])]
    total = sum(lengths)

    def at(s):
        for i, size in enumerate(lengths):
            if s <= size:
                a, b = ring[i], ring[i + 1]
                return i, (a[0] + (b[0] - a[0]) * s / size, a[1] + (b[1] - a[1]) * s / size)
            s -= size
        return len(lengths) - 1, ring[-1]

    stop, last = at(where * total)
    start, first = at(where * total + gap)
    line = [first, *ring[start + 1:-1], *ring[:stop + 1], last]
    return [p for i, p in enumerate(line) if i == 0 or math.dist(p, line[i - 1]) > 1e-3]


def corner(a, b, c) -> float:
    one, two = math.atan2(b[1] - a[1], b[0] - a[0]), math.atan2(c[1] - b[1], c[0] - b[0])
    return abs((two - one + math.pi) % (2 * math.pi) - math.pi)


class Field:
    def __init__(self):
        import numpy as np
        self.np = np
        axis = np.arange(LOW, HIGH + STEP, STEP, dtype=np.float32)
        self.x, self.y = np.meshgrid(axis, axis)
        self.count = len(axis)

    def around(self, a, b, reach):
        """The samples a stroke can touch, as a pair of slices."""
        def span(one, two):
            low = max(0, int((min(one, two) - reach - LOW) / STEP))
            return slice(low, min(self.count, int((max(one, two) + reach - LOW) / STEP) + 2))
        return span(a[1], b[1]), span(a[0], b[0])

    def add(self, out, a, b, wa, wb, flat=(False, False)):
        """Joins a segment to a field, only where it can show."""
        box = self.around(a, b, max(wa, wb) + .6)
        self.np.maximum(out[box], self.segment(a, b, wa, wb, flat, box), out=out[box])

    def empty(self):
        return self.np.full_like(self.x, -99.0)

    def disc(self, x, y, r):
        return r - self.np.hypot(self.x - x, self.y - y)

    def segment(self, a, b, wa, wb, flat=(False, False), box=...):
        np, x, y = self.np, self.x[box], self.y[box]
        dx, dy = b[0] - a[0], b[1] - a[1]
        size = math.hypot(dx, dy) or 1e-6
        along = ((x - a[0]) * dx + (y - a[1]) * dy) / size
        t = np.clip(along / size, 0, 1)
        away = np.hypot(x - a[0] - t * dx, y - a[1] - t * dy)
        field = wa + (wb - wa) * t - away
        if flat[0]:
            field = np.minimum(field, along)
        if flat[1]:
            field = np.minimum(field, size - along)
        return field

    def inside(self, points):
        """Signed distance to a polygon, positive inside."""
        np = self.np
        nearest, within = np.full_like(self.x, 99.0), np.zeros(self.x.shape, dtype=bool)
        for a, b in zip(points, points[1:] + points[:1]):
            nearest = np.minimum(nearest, -self.segment(a, b, 0, 0))
            if a[1] != b[1]:
                cross = (a[1] > self.y) != (b[1] > self.y)
                within ^= cross & (self.x < (b[0] - a[0]) * (self.y - a[1]) / (b[1] - a[1]) + a[0])
        return np.where(within, nearest, -nearest)


def width(hand: dict, a, b, along: float, total: float, closed: bool) -> float:
    """Half the stroke at one point, for the hands that press and lift."""
    half = hand["half"]
    t = along / total if total else 0
    if "taper" in hand:
        thick, thin = hand["taper"]
        half = (thick + thin) / 2 + (thick - thin) / 2 * math.cos(math.tau * t) if closed else thick + (thin - thick) * t
    if "leaf" in hand:
        thin, thick = hand["leaf"]
        half = thin + (thick - thin) * (math.sin(math.tau * t) ** 2 if closed else abs(math.sin(math.pi * t))) ** .7
    if "moon" in hand:
        light = ((24 - a[0]) + a[1] - 24) / 17
        half += hand["moon"] * max(-1, min(1, light)) * .8
    if "flat" in hand:
        across, down = hand["flat"]
        slope = abs(math.sin(math.atan2(b[1] - a[1], b[0] - a[0])))
        half = across + (down - across) * slope
    if "ripple" in hand and closed and total > 14:
        rise, count = hand["ripple"]
        half += rise * abs(math.cos(math.pi * count * t)) ** 5
    for name, size in (("sprout", 2.4), ("petal", 2.8)):
        if name in hand and not closed and total > 3:
            near = along if name == "sprout" else min(along, total - along)
            half += (hand[name] - half) * max(0, 1 - near / size) ** 1.4
    return half


def free(tip, ring, lines, room: float) -> bool:
    """Whether a stroke ends in the open and not on another one."""
    for points, closed in lines:
        if points[0] == ring[0] and points[-1] == ring[-1]:
            continue
        for a, b in zip(points, points[1:] + points[:1] if closed else points[1:]):
            size = math.dist(a, b) or 1
            t = max(0, min(1, ((tip[0] - a[0]) * (b[0] - a[0]) + (tip[1] - a[1]) * (b[1] - a[1])) / size ** 2))
            if math.dist(tip, (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)) < room:
                return False
    return True


def stroke(field: Field, path: str, hand: dict, plain: bool = False):
    """A path drawn by a hand. `plain` leaves out what only suits a long line."""
    np = field.np
    out = field.empty()
    holes, petals = [], []
    lines = flatten(path, hand.get("facet", 0)) if path else []
    for points, closed in lines:
        ring = points + points[:1] if closed else points
        if len(ring) == 1:
            out = np.maximum(out, field.disc(*ring[0], hand["half"] * 1.1))
            continue
        lengths = [math.dist(a, b) for a, b in zip(ring, ring[1:])]
        total = sum(lengths)
        stitch = hand.get("stitch") if (closed or total > 20) and not plain else None
        if stitch:
            on, off = stitch
            count = max(1, round((total + (0 if closed else off)) / (on + off)))
            pitch = (total + (0 if closed else off)) / count
        if closed and "open" in hand and total > 14 and not plain:
            # The ring starts after the gap and stops before it.
            ring, closed = opened(ring, *hand["open"]), False
            lengths = [math.dist(a, b) for a, b in zip(ring, ring[1:])]
            total = sum(lengths)
        walked = 0.0
        for i, (a, b) in enumerate(zip(ring, ring[1:])):
            size = lengths[i]
            steps = max(1, math.ceil(size / .8)) if not stitch else 1
            if stitch:
                first = math.floor(walked / pitch)
                for k in range(first, math.floor((walked + size) / pitch) + 1):
                    start, stop = max(walked, k * pitch), min(walked + size, k * pitch + pitch - off)
                    if stop > start:
                        p, q = ((a[0] + (b[0] - a[0]) * (s - walked) / size, a[1] + (b[1] - a[1]) * (s - walked) / size) for s in (start, stop))
                        field.add(out, p, q, hand["half"], hand["half"])
                walked += size
                continue
            first, last = not closed and i == 0, not closed and i == len(ring) - 2
            square = hand["ends"] in ("butt", "blade")
            for k in range(steps):
                p, q = ((a[0] + (b[0] - a[0]) * s / steps, a[1] + (b[1] - a[1]) * s / steps) for s in (k, k + 1))
                one = width(hand, p, q, walked + size * k / steps, total, closed)
                two = width(hand, p, q, walked + size * (k + 1) / steps, total, closed)
                field.add(out, p, q, one, two, (square and first and k == 0, square and last and k == steps - 1))
            # A square hand keeps its corners: the disc of the joint is not enough.
            if square and (closed or i + 2 < len(ring)):
                after = ring[i + 2] if i + 2 < len(ring) else ring[1]
                turn = corner(a, b, after)
                if .6 < turn < 2.2:
                    one, two = (width(hand, *pair, walked, total, closed) for pair in ((a, b), (b, after)))
                    ux, uy = (b[0] - a[0]) / size, (b[1] - a[1]) / size
                    far = math.dist(b, after) or 1
                    vx, vy = (after[0] - b[0]) / far, (after[1] - b[1]) / far
                    reach = min(math.tan(turn / 2), 1 if hand["ends"] == "blade" else 1.6)
                    ahead = field.segment((b[0] - ux, b[1] - uy), (b[0] + ux * two * reach, b[1] + uy * two * reach), one, one, (True, True))
                    back = field.segment((b[0] - vx * one * reach, b[1] - vy * one * reach), (b[0] + vx, b[1] + vy), two, two, (True, True))
                    if hand["ends"] == "blade":
                        # Steel is chamfered, not pointed.
                        ox, oy = ux - vx, uy - vy
                        norm = math.hypot(ox, oy) or 1
                        cut = one * 1.12 - ((field.x - b[0]) * ox + (field.y - b[1]) * oy) / norm
                        ahead, back = np.minimum(ahead, cut), np.minimum(back, cut)
                    out = np.maximum(out, np.maximum(ahead, back))
            walked += size
        if closed and "bead" in hand and total > 14 and not plain:
            out = np.maximum(out, field.disc(*ring[0], hand["bead"] * 1.1))
        if closed or plain:
            continue
        for tip, before in ((ring[0], ring[1]), (ring[-1], ring[-2])):
            size = math.dist(tip, before)
            ux, uy = (tip[0] - before[0]) / size, (tip[1] - before[1]) / size
            if hand["ends"] == "blade" and total > 3:
                # The end leaves on the slant, always to the same side.
                along = (field.x - tip[0]) * ux + (field.y - tip[1]) * uy
                across = -(field.x - tip[0]) * uy + (field.y - tip[1]) * ux
                near = np.hypot(field.x - tip[0], field.y - tip[1]) < 2.2
                out = np.where(near, np.minimum(out, (-along - across * .75) / 1.25 + .1), out)
            if "bead" in hand and total > 4:
                out = np.maximum(out, field.disc(*tip, hand["bead"]))
            if "bubble" in hand and total > 5:
                outer, inner = hand["bubble"]
                out = np.maximum(out, field.disc(*tip, outer))
                holes.append(field.disc(*tip, inner))
            if "crystal" in hand and total > 4:
                r = hand["crystal"]
                out = np.maximum(out, (r - np.abs(field.x - tip[0]) - np.abs(field.y - tip[1])) / math.sqrt(2))
        # One petal, and never under an upright: a pause would read as "!!".
        if "adrift" in hand and not petals and total > 9 and math.dist(ring[-1], ring[-2]) > 4 and abs(ring[-1][0] - ring[-2][0]) > 1:
            petal, gap = hand["adrift"]
            if free(ring[-1], ring, lines, petal + gap + hand["half"]):
                holes.append(field.disc(*ring[-1], petal + gap))
                petals.append(field.disc(*ring[-1], petal))
    for hole in holes:
        out = np.minimum(out, -hole)
    for petal in petals:
        out = np.maximum(out, petal)
    return out


def finish(field: Field, shape, hand: dict, whole: bool):
    if "crack" in hand and whole:
        # Kintsugi: one mended crack crosses the whole piece.
        line = [(3, 24.5), (7.2, 17.6), (9.4, 16.4), (13.6, 9.4), (15.2, 8.6), (21, -.5)]
        crack = field.empty()
        for a, b in zip(line, line[1:]):
            crack = field.np.maximum(crack, field.segment(a, b, hand["crack"], hand["crack"]))
        shape = field.np.minimum(shape, -crack)
    return shape


def draw(field: Field, glyph, hand: dict, chosen: bool):
    np = field.np
    body, detail, dots = glyph
    chosen = chosen or glyph in (GLYPHS["arrow_drop_down"], GLYPHS["arrow_drop_up"])
    edge = field.empty()
    for path in body:
        edge = np.maximum(edge, stroke(field, path, hand))
    # Stitches are for the edge of the piece; what is inside has to be read.
    lines = stroke(field, detail, hand, plain="stitch" in hand and bool(body))
    points = field.empty()
    for x, y, r in dots:
        points = np.maximum(points, field.disc(x, y, r))
    if not chosen:
        return finish(field, np.maximum(np.maximum(edge, lines), points), hand, bool(body))
    if not body:
        # Nothing to fill: chosen is the same line with more weight.
        return finish(field, np.maximum(lines + .3, points + .3), hand, False)
    solid = field.empty()
    for path in body:
        for points_, _ in flatten(path, hand.get("facet", 0)):
            solid = np.maximum(solid, field.inside(points_) + hand["half"] * .9)
    cut = dict(hand, half=min(hand["half"], .8))
    marks = np.maximum(stroke(field, detail, cut, plain=True), points)
    core = solid - .35
    # Over the solid a mark is a cut; outside it, a stroke like any other.
    return finish(field, np.maximum(np.minimum(solid, -marks), np.minimum(np.maximum(lines, points), -core - .5)), hand, True)


def trace(field: Field, shape) -> list[list[tuple[float, float]]]:
    """Marching squares, with each crossing placed on the sampled slope."""
    np = field.np
    shape = np.where(np.abs(shape) < 1e-6, -1e-6, shape)
    inside = shape > 0
    code = inside[:-1, :-1] * 1 + inside[:-1, 1:] * 2 + inside[1:, 1:] * 4 + inside[1:, :-1] * 8
    follow: dict = {}
    # Edges of a cell: 0 top, 1 right, 2 bottom, 3 left; the solid stays on the right.
    table = {1: [(3, 0)], 2: [(0, 1)], 3: [(3, 1)], 4: [(1, 2)], 5: [(3, 0), (1, 2)], 6: [(0, 2)], 7: [(3, 2)], 8: [(2, 3)],
             9: [(2, 0)], 10: [(0, 1), (2, 3)], 11: [(2, 1)], 12: [(1, 3)], 13: [(1, 0)], 14: [(0, 3)]}
    for r, c in zip(*np.nonzero((code > 0) & (code < 15))):
        r, c = int(r), int(c)
        name = {0: (r, c, 0), 1: (r, c + 1, 1), 2: (r + 1, c, 0), 3: (r, c, 1)}
        for start, stop in table[int(code[r, c])]:
            follow[name[start]] = name[stop]

    def place(edge):
        r, c, down = edge
        a = float(shape[r, c])
        b = float(shape[r + 1, c] if down else shape[r, c + 1])
        t = a / (a - b)
        return (LOW + (c + (0 if down else t)) * STEP, LOW + (r + (t if down else 0)) * STEP)

    loops = []
    while follow:
        start, here = next(iter(follow.items()))
        loop = [start]
        del follow[start]
        while here != start:
            loop.append(here)
            here = follow.pop(here)
        loops.append([place(edge) for edge in loop])
    return loops


def simplify(loop):
    """Douglas and Peucker over a closed loop."""
    def keep(points):
        stack, kept = [(0, len(points) - 1)], {0, len(points) - 1}
        while stack:
            a, b = stack.pop()
            if b - a < 2:
                continue
            (ax, ay), (bx, by) = points[a], points[b]
            dx, dy = bx - ax, by - ay
            size = math.hypot(dx, dy)
            far, at = 0.0, a
            for i in range(a + 1, b):
                px, py = points[i][0] - ax, points[i][1] - ay
                gap = abs(px * dy - py * dx) / size if size > 1e-9 else math.hypot(px, py)
                if gap > far:
                    far, at = gap, i
            if far > TOLERANCE:
                kept.add(at)
                stack += [(a, at), (at, b)]
        return [points[i] for i in sorted(kept)]

    far = max(range(len(loop)), key=lambda i: math.dist(loop[i], loop[0]))
    return keep(loop[:far + 1])[:-1] + keep(loop[far:] + loop[:1])[:-1]


def area(loop) -> float:
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(loop, loop[1:] + loop[:1])) / 2


def outlines(job):
    name, theme, chosen = job
    field = outlines.field = getattr(outlines, "field", None) or Field()
    loops = [simplify(loop) for loop in trace(field, draw(field, GLYPHS[name], HANDS[theme], chosen))]
    return [[(round(x * UNITS / 24), round((24 - y) * UNITS / 24)) for x, y in loop]
            for loop in loops if len(loop) > 2 and abs(area(loop)) > .12]


def build(theme: str, drawn: dict) -> bytes:
    from io import BytesIO

    from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
    from fontTools.fontBuilder import FontBuilder
    from fontTools.pens.ttGlyphPen import TTGlyphPen

    letters = {"underscore": "_", **{c: c for c in "abcdefghijklmnopqrstuvwxyz"},
               **{f"n{d}": str(d) for d in range(10)}}
    by_letter = {letter: glyph for glyph, letter in letters.items()}
    order = [".notdef", *letters, *(f"i.{n}" for n in sorted(GLYPHS)), *(f"i.{n}.on" for n in sorted(GLYPHS))]
    fonts = FontBuilder(UNITS, isTTF=True)
    fonts.setupGlyphOrder(order)
    fonts.setupCharacterMap({ord(c): g for g, c in letters.items()})
    shapes, metrics = {}, {}
    for glyph in order:
        pen = TTGlyphPen(None)
        if glyph.startswith("i."):
            _, name, *chosen = glyph.split(".")
            for loop in drawn[(name, theme, bool(chosen))]:
                pen.moveTo(loop[0])
                for point in loop[1:]:
                    pen.lineTo(point)
                pen.closePath()
        shapes[glyph] = pen.glyph()
        metrics[glyph] = (UNITS if glyph.startswith("i.") else 0, 0)
    fonts.setupGlyf(shapes)
    glyf = fonts.font["glyf"]
    fonts.setupHorizontalMetrics({g: (w, getattr(glyf[g], "xMin", 0) or 0) for g, (w, _) in metrics.items()})
    fonts.setupHorizontalHeader(ascent=ASCENT, descent=-DESCENT)
    family = f"Cortetsu {theme.capitalize()}"
    fonts.setupNameTable({"familyName": family, "styleName": "Regular", "uniqueFontIdentifier": family,
                          "fullName": family, "psName": f"Cortetsu-{theme.capitalize()}", "version": f"Version 1.000;{source()}"})
    fonts.setupOS2(sTypoAscender=ASCENT, sTypoDescender=-DESCENT, sTypoLineGap=0, usWinAscent=ASCENT, usWinDescent=DESCENT)
    fonts.setupPost(keepGlyphNames=False)
    names = {**{n: n for n in GLYPHS}, **ALIASES}
    rules = "\n".join(f"  sub {' '.join(by_letter[c] for c in name)} by i.{names[name]};"
                      for name in sorted(names, key=lambda n: (-len(n), n)))
    chosen = "\n".join(f"  sub i.{n} by i.{n}.on;" for n in sorted(GLYPHS))
    addOpenTypeFeaturesFromString(fonts.font, f"feature liga {{\n{rules}\n}} liga;\nfeature ss01 {{\n{chosen}\n}} ss01;\n")
    head = fonts.font["head"]
    head.created = head.modified = 3849984000     # the same sources give the same bytes
    fonts.font.recalcTimestamp = False
    out = BytesIO()
    fonts.save(out)
    return out.getvalue()


def source() -> str:
    return hashlib.sha256(b"".join((HERE / n).read_bytes() for n in ("icon_skeletons.py", Path(__file__).name))).hexdigest()


def table() -> str:
    names = {n: 1 for n in sorted({*GLYPHS, *ALIASES})}
    return ("// Generated by scripts/assets/build-icon-fonts.py. Do not hand-edit.\n.pragma library\n\n"
            f"// Which drawings these fonts come from.\nvar source = \"{source()}\";\n\n"
            "// Icons with a Cortetsu drawing. Any other name stays in Material Symbols.\n"
            f"var names = {json.dumps(names, separators=(',', ':'))};\n\n"
            "function has(name) {\n    return names[name] === 1;\n}\n")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--only", action="append", choices=list(HANDS))
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args()
    if args.check:
        wrong = [] if TABLE.is_file() and TABLE.read_text(encoding="utf-8") == table() else [TABLE.name]
        # Each font names the drawings it was made from (UTF-16 in its name table).
        stamp = source().encode("utf-16-be")
        wrong += [f"{t}.ttf" for t in HANDS if not (OUT / f"{t}.ttf").is_file() or stamp not in (OUT / f"{t}.ttf").read_bytes()]
        if wrong:
            print("run scripts/assets/build-icon-fonts.py: out of date:", ", ".join(wrong))
        return 1 if wrong else 0
    themes = args.only or list(HANDS)
    jobs = [(name, theme, chosen) for theme in themes for name in sorted(GLYPHS) for chosen in (False, True)]
    with ProcessPoolExecutor(max_workers=8) as pool:
        drawn = dict(zip(jobs, pool.map(outlines, jobs, chunksize=24)))
    args.out.mkdir(parents=True, exist_ok=True)
    total = 0
    for theme in themes:
        data = build(theme, drawn)
        total += len(data)
        (args.out / f"{theme}.ttf").write_bytes(data)
    if not args.only:
        TABLE.write_text(table(), encoding="utf-8")
    print(f"{len(GLYPHS)} drawings, {len(themes)} hands, {total // 1024} KiB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
