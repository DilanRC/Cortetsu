.pragma library

// Geometry of desktop widgets. Pure functions, no QML objects.
//
// A widget is stored by the centre of its box as a fraction of its monitor
// (cx, cy in 0..1), not in pixels: the same layout survives a new
// resolution, a scale change or the laptop panel at 1.25. The box is then
// clamped inside the usable area, which leaves a margin and the edge the
// Hub sits on, so a widget never ends up under the Hub or off screen.

var margin = 24;
var gridStep = 8;
var snapReach = 10;
var maxWidgets = 24;
var maxNoteLength = 4000;

var types = ["clock", "date", "weather", "battery", "system", "storage", "network", "media", "note", "monitors", "orbital", "actions", "cpu", "memory", "radeon", "nvidia", "temperature", "sound", "agenda", "focus"];
var sizes = ["s", "m", "l"];
var scales = { s: 0.8, m: 1, l: 1.3 };
var baseSizes = {
    clock: [360, 156], date: [272, 294], weather: [300, 186], battery: [232, 154],
    system: [320, 218], storage: [300, 162], network: [300, 206], media: [348, 162], note: [264, 230],
    monitors: [420, 200], orbital: [300, 170], actions: [310, 154],
    cpu: [270, 170], memory: [270, 170], radeon: [270, 170], nvidia: [270, 170], temperature: [280, 178], sound: [260, 292],
    agenda: [340, 204], focus: [320, 170]
};
// The faces of the clock, and the box of the ones that are not a line.
var faces = ["line", "stack", "dial"];
var faceSizes = { stack: [240, 330], dial: [250, 250] };
// What the next hours add under the weather.
var hoursHeight = 130;

function validType(type) {
    return types.indexOf(type) >= 0;
}

function sizeOf(entry) {
    var base = (entry.type === "clock" && faceSizes[entry.face]) || baseSizes[entry.type] || [240, 140];
    var extra = entry.type === "weather" && entry.hours ? hoursHeight : 0;
    var scale = scales[entry.size] || 1;
    return { w: Math.round(base[0] * scale), h: Math.round((base[1] + extra) * scale) };
}

// The part of the monitor widgets may use: a margin on every side plus what
// the Hub reserves on its edge (HubAnchor.reserved).
function area(screenW, screenH, reserved) {
    var r = reserved || { top: 0, bottom: 0, left: 0, right: 0 };
    return {
        x0: margin + r.left, y0: margin + r.top,
        x1: Math.max(margin + r.left, screenW - margin - r.right),
        y1: Math.max(margin + r.top, screenH - margin - r.bottom)
    };
}

function clamp(value, low, high) {
    return Math.max(low, Math.min(high, value));
}

function clampBox(x, y, w, h, a) {
    return {
        x: Math.round(clamp(x, a.x0, Math.max(a.x0, a.x1 - w))),
        y: Math.round(clamp(y, a.y0, Math.max(a.y0, a.y1 - h))),
        w: w, h: h
    };
}

// A widget placed by a scene hangs from a corner, an edge or the middle of the
// usable area, at a distance in pixels: a new scale or resolution keeps that
// margin. (dx, dy) grow to the right and down whatever the anchor is.
var anchors = ["top-left", "top-center", "top-right", "middle-left", "middle-center", "middle-right", "bottom-left", "bottom-center", "bottom-right"];

function validAnchor(anchor) {
    return anchors.indexOf(anchor) >= 0;
}

function anchorOrigin(anchor, w, h, a) {
    var part = anchor.split("-");
    return {
        x: part[1] === "left" ? a.x0 : part[1] === "right" ? a.x1 - w : Math.round((a.x0 + a.x1 - w) / 2),
        y: part[0] === "top" ? a.y0 : part[0] === "bottom" ? a.y1 - h : Math.round((a.y0 + a.y1 - h) / 2)
    };
}

function placeBox(anchor, dx, dy, w, h, a) {
    var o = anchorOrigin(anchor, w, h, a);
    return clampBox(o.x + dx, o.y + dy, w, h, a);
}

// The anchor a box is nearest to (or the one it already has) and how far.
function anchorOf(rect, a, keep) {
    var best = null;
    (validAnchor(keep) ? [keep] : anchors).forEach(function (anchor) {
        var o = anchorOrigin(anchor, rect.w, rect.h, a);
        var dx = Math.round(rect.x - o.x), dy = Math.round(rect.y - o.y);
        var far = Math.abs(dx) + Math.abs(dy);
        if (!best || far < best.far)
            best = { anchor: anchor, dx: dx, dy: dy, far: far };
    });
    return { anchor: best.anchor, dx: best.dx, dy: best.dy };
}

function rectFor(entry, screenW, screenH, reserved) {
    var s = sizeOf(entry);
    if (validAnchor(entry.anchor))
        return placeBox(entry.anchor, Number(entry.dx) || 0, Number(entry.dy) || 0, s.w, s.h, area(screenW, screenH, reserved));
    var x = (isFinite(entry.cx) ? Number(entry.cx) : 0.5) * screenW - s.w / 2;
    var y = (isFinite(entry.cy) ? Number(entry.cy) : 0.5) * screenH - s.h / 2;
    return clampBox(x, y, s.w, s.h, area(screenW, screenH, reserved));
}

function centreFor(rect, screenW, screenH) {
    return {
        cx: clamp((rect.x + rect.w / 2) / Math.max(1, screenW), 0, 1),
        cy: clamp((rect.y + rect.h / 2) / Math.max(1, screenH), 0, 1)
    };
}

// Lines a moving box can rest on: the usable area's edges and middle, and
// the edges and middles of the other boxes. Returns the snapped position and
// the guides that caught it (for drawing). Without a guide in reach the box
// rests on an 8 px grid.
function snap(rect, others, screenW, screenH, reserved) {
    var a = area(screenW, screenH, reserved);
    var xs = [a.x0, a.x1, (a.x0 + a.x1) / 2];
    var ys = [a.y0, a.y1, (a.y0 + a.y1) / 2];
    for (var i = 0; i < others.length; i++) {
        var o = others[i];
        xs.push(o.x, o.x + o.w, o.x + o.w / 2);
        ys.push(o.y, o.y + o.h, o.y + o.h / 2);
    }
    var bx = axis(rect.x, rect.w, xs);
    var by = axis(rect.y, rect.h, ys);
    var box = clampBox(bx.start, by.start, rect.w, rect.h, a);
    var guides = [];
    if (bx.line !== null)
        guides.push({ vertical: true, at: bx.line });
    if (by.line !== null)
        guides.push({ vertical: false, at: by.line });
    return { x: box.x, y: box.y, guides: guides };
}

function axis(start, size, lines) {
    var best = { start: Math.round(start / gridStep) * gridStep, line: null };
    var reach = snapReach;
    var points = [start, start + size / 2, start + size];
    for (var i = 0; i < lines.length; i++) {
        for (var p = 0; p < points.length; p++) {
            var gap = Math.abs(lines[i] - points[p]);
            if (gap < reach) {
                reach = gap;
                best = { start: start + lines[i] - points[p], line: lines[i] };
            }
        }
    }
    return best;
}

// Where a new widget appears: near the centre, stepped so that several
// added in a row do not stack exactly.
function spawnCentre(countOnScreen) {
    var step = (countOnScreen % 6) * 0.03;
    return { cx: 0.5 + step, cy: 0.42 + step };
}

function newId() {
    return "w" + Date.now().toString(36) + Math.floor(Math.random() * 1e6).toString(36);
}

// A preference entry, or null if it cannot be shown. Unknown fields are
// dropped; a damaged file never breaks the desktop.
function sanitise(entry) {
    if (!entry || typeof entry !== "object" || !validType(entry.type))
        return null;
    var out = {
        id: typeof entry.id === "string" && entry.id.length > 0 ? entry.id.slice(0, 64) : newId(),
        type: entry.type,
        screen: typeof entry.screen === "string" ? entry.screen.slice(0, 64) : "",
        cx: isFinite(entry.cx) ? clamp(Number(entry.cx), 0, 1) : 0.5,
        cy: isFinite(entry.cy) ? clamp(Number(entry.cy), 0, 1) : 0.5,
        size: sizes.indexOf(entry.size) >= 0 ? entry.size : "m"
    };
    if (validAnchor(entry.anchor) && isFinite(entry.dx) && isFinite(entry.dy)) {
        out.anchor = entry.anchor;
        out.dx = clamp(Math.round(entry.dx), -16384, 16384);
        out.dy = clamp(Math.round(entry.dy), -16384, 16384);
    }
    if (entry.hidden === true)
        out.hidden = true;
    if (entry.type === "clock")
        out.showDate = entry.showDate !== false;
    if (entry.type === "clock" && faces.indexOf(entry.face) > 0)
        out.face = entry.face;
    if (entry.type === "weather" && entry.hours === true)
        out.hours = true;
    if (entry.type === "note")
        out.text = typeof entry.text === "string" ? entry.text.slice(0, maxNoteLength) : "";
    return out;
}

function sanitiseList(list) {
    if (!Array.isArray(list))
        return [];
    var out = [];
    var seen = {};
    for (var i = 0; i < list.length && out.length < maxWidgets; i++) {
        var entry = sanitise(list[i]);
        if (entry && !seen[entry.id]) {
            seen[entry.id] = true;
            out.push(entry);
        }
    }
    return out;
}

// Cortetsu 2.x had one desktop clock with a nine-point position. On the
// first load without a widget list it becomes a clock widget in the same
// place, on every connected monitor's first screen ("" = first screen).
var legacyCentres = {
    "top-left": [0.16, 0.12], "top-center": [0.5, 0.12], "top-right": [0.84, 0.12],
    "middle-left": [0.16, 0.5], "middle-center": [0.5, 0.5], "middle-right": [0.84, 0.5],
    "bottom-left": [0.16, 0.86], "bottom-center": [0.5, 0.86], "bottom-right": [0.84, 0.86]
};

function legacyClock(position, showDate) {
    var c = legacyCentres[position] || legacyCentres["top-left"];
    return { id: newId(), type: "clock", screen: "", cx: c[0], cy: c[1], size: "m", showDate: showDate !== false };
}
